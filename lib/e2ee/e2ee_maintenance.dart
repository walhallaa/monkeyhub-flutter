part of 'e2ee_service.dart';

/// MLS group maintenance for existing DM groups (docs/design/e2ee.html 8.5,
/// 8.6, 8.9): commit the removals the server flagged (`pendingLeaves`) and add
/// every live keyed device of the room's people that holds no leaf yet, in ONE
/// commit.
///
/// Lazy and coalesced (design 16): it runs on room open and before an
/// encrypted send, once at a time per room, with no subscription behind it.
/// The membership check (`getAccountKeys`) is throttled per room; a flagged
/// removal always forces it. Backend cost of one run that finds nothing to do:
/// 1 `groupFor` read, plus 1 `getAccountKeys` read at most once per
/// [E2eeService.membershipCheckEveryMs] per room. A commit adds 1 mutation
/// (+1 claim mutation when devices are added).

/// The leaf index each of [adds] new members will take: removals apply first,
/// then each add takes the lowest free leaf (MLS fills the leftmost blank
/// leaf, else extends the tree). The commit is posted BEFORE it is merged, so
/// the leaves the server records have to be predicted; the engine test
/// `change_members_removes_and_adds_in_one_commit_with_predictable_leaves`
/// pins the rule.
@visibleForTesting
List<int> predictAddedLeaves(
  Iterable<int> occupied,
  Iterable<int> removed,
  int adds,
) {
  final used = {...occupied}..removeAll(removed);
  final out = <int>[];
  var next = 0;
  for (var i = 0; i < adds; i++) {
    while (used.contains(next)) {
      next++;
    }
    used.add(next);
    out.add(next);
  }
  return out;
}

extension _E2eeMaintenance on E2eeService {
  /// Brings [roomId]'s group in line with the server: applies commits we have
  /// not seen, then commits pending removals and missing devices if there are
  /// any. Returns true when a commit was posted. Coalesced per room.
  /// [force] skips the membership-check throttle. [freshRef] says
  /// `_refs[roomId]` was read a moment ago (saves one read).
  Future<bool> _maintainRoom(
    String roomId, {
    bool force = false,
    bool freshRef = false,
  }) {
    final running = _maintaining[roomId];
    if (running != null) return running;
    final run = _maintainRoomRun(roomId, force: force, freshRef: freshRef)
        .whenComplete(() {
      // A block body: returning the removed future would make it wait on itself.
      _maintaining.remove(roomId);
    });
    return _maintaining[roomId] = run;
  }

  Future<bool> _maintainRoomRun(
    String roomId, {
    required bool force,
    required bool freshRef,
  }) async {
    if (!active) return false;
    await ensureReady();
    if (_status != E2eeStatus.ready) return false;
    final me = userId();
    final peer = peerOf(roomId);
    final mine = _deviceKeyId;
    if (me == null || peer == null || mine == null) return false;

    // Key packages already claimed by this run survive a lost race: a claim
    // is consumed on the server, the package itself is still good.
    final claimed = <String, Uint8List>{};
    for (var attempt = 0; attempt < 2; attempt++) {
      var ref = (attempt == 0 && freshRef) ? _refs[roomId] : null;
      ref ??= await api.e2eeGroupFor(roomId);
      if (ref == null) return false;
      _refs[roomId] = ref;
      var mls = await _mlsId(ref.groupId);
      if (mls == null) {
        // Not opened yet: a welcome may be waiting.
        await _ensureLocalGroup(roomId);
        mls = await _mlsId(ref.groupId);
        if (mls == null) return false; // not (or no longer) in this group
      } else {
        await _catchUp(roomId, ref.groupId, mls, ref.epoch);
        mls = await _mlsId(ref.groupId);
        if (mls == null) return false; // a commit removed this device
      }

      final now = _nowMs();
      // The server's `needsAdds` says whether a keyed device holds no leaf:
      // false means the account-keys read is skipped outright. Without the
      // signal (older backend, big roster) the 5 minute throttle applies.
      final signal = ref.needsAdds;
      bool elapsed(Map<String, int> at) =>
          now - (at[roomId] ?? -E2eeService.membershipCheckEveryMs) >=
          E2eeService.membershipCheckEveryMs;
      final due = force ||
          attempt > 0 ||
          ref.pendingRemovals > 0 ||
          (signal == true ? elapsed(_addsStuckAt) : signal == null && elapsed(_membershipCheckedAt));
      if (!due) {
        // The server said nothing is missing: that is a completed check.
        if (signal == false) _membershipCheckedAt[roomId] = now;
        return false;
      }

      final localEpoch = await e2ee.groupEpoch(mls);
      final members = await e2ee.groupMembers(mls);

      var removes = <int>[];
      if (ref.pendingRemovals > 0) {
        final pl = await api.e2eePendingLeaves(ref.groupId);
        if (pl != null) {
          if (pl.epoch != localEpoch) continue; // behind: catch up, look again
          removes = [
            for (final i in pl.leafIndexes)
              if (members.any((m) => m.leafIndex == i && !m.isSelf)) i,
          ]..sort();
        }
      }

      final keys = await api.e2eeAccountKeys([me, peer], roomId: roomId);
      _membershipCheckedAt[roomId] = now;
      final usable = keys.length >= 2 && keys.every((k) => !k.forbidden && k.askPublic != null);
      final missing = <E2eeDeviceRow>[];
      if (usable) {
        for (final k in keys) {
          for (final d in k.devices) {
            if (d.deviceKeyId == mine) continue;
            if (members.any((m) => E2eeService._same(m.deviceSigPub, d.sigPublic))) continue;
            missing.add(d);
          }
        }
      }
      final need = [for (final d in missing) if (!claimed.containsKey(d.deviceKeyId)) d.deviceKeyId];
      if (need.isNotEmpty) {
        final claims = await api.e2eeClaimKeyPackages(need, roomId: roomId);
        unawaited(refillIfLow());
        for (final c in claims) {
          if (c.usable) claimed[c.deviceKeyId] = c.kp!;
        }
      }
      final adds = [for (final d in missing) if (claimed.containsKey(d.deviceKeyId)) d];
      if (adds.isEmpty && removes.isEmpty) {
        if (missing.isNotEmpty) _addsStuckAt[roomId] = now;
        return false;
      }
      _addsStuckAt.remove(roomId);

      final commit = await e2ee.changeMembers(
        groupId: mls,
        leafIndices: removes,
        keyPackages: [for (final d in adds) claimed[d.deviceKeyId]!],
        pins: _pins(keys),
      );
      var leavesPredicted = const <int>[];
      try {
        final info = commit.groupInfo;
        final welcome = commit.welcome;
        if (info == null) throw StateError('commit carries no GroupInfo');
        if (adds.isNotEmpty && welcome == null) {
          throw StateError('commit carries no welcome');
        }
        final leaves = predictAddedLeaves(
          [for (final m in members) m.leafIndex],
          removes,
          adds.length,
        );
        await api.e2eeCommit(
          groupId: ref.groupId,
          epoch: i64(commit.epochBefore),
          senderDeviceKeyId: mine,
          commit: commit.commit,
          groupInfo: info,
          addLeaves: [
            for (var i = 0; i < adds.length; i++)
              (deviceKeyId: adds[i].deviceKeyId, leafIndex: leaves[i]),
          ],
          removeLeafIndexes: removes,
          welcomes: [
            for (final d in adds)
              (targetDeviceKeyId: d.deviceKeyId, welcome: welcome!),
          ],
        );
        leavesPredicted = leaves;
      } catch (e) {
        // Rejected (or never posted): drop the pending commit.
        try {
          await e2ee.discardPendingCommit(mls);
        } catch (_) {}
        if (attempt == 0 && E2eeService._isStale(e)) continue;
        rethrow;
      }
      // Accepted: only now does the commit become our state.
      await e2ee.mergePendingCommit(mls);
      await _checkLeaves(mls, adds, leavesPredicted);
      _refs.remove(roomId);
      _failed.clear();
      return true;
    }
    return false;
  }

  Future<void> _checkLeaves(
    Uint8List mls,
    List<E2eeDeviceRow> adds,
    List<int> predicted,
  ) async {
    try {
      final now = await e2ee.groupMembers(mls);
      for (var i = 0; i < adds.length; i++) {
        final m = now.where((m) => E2eeService._same(m.deviceSigPub, adds[i].sigPublic));
        if (m.isEmpty || m.first.leafIndex != predicted[i]) {
          debugPrint('E2ee leaf prediction mismatch for ${adds[i].deviceKeyId}');
        }
      }
    } catch (e) {
      debugPrint('E2ee leaf check failed: $e');
    }
  }

  // ---- self-heal (design 8.9) -------------------------------------------

  /// A device that cannot process the group's state rejoins by external
  /// commit with the current GroupInfo; if that fails, any member resets the
  /// room's group (a new group, the old one retired, its history still
  /// readable where keys exist). Throttled per room ([E2eeService.healEveryMs]),
  /// coalesced, never throws. True when this device is back in a working group.
  Future<bool> _healRoom(String roomId, String convexId) {
    final running = _healing[roomId];
    if (running != null) return running;
    final last = _healedAt[roomId];
    if (last != null && _nowMs() - last < E2eeService.healEveryMs) {
      return Future.value(false);
    }
    _healedAt[roomId] = _nowMs();
    final run = _healRun(roomId, convexId).then((ok) => ok, onError: (Object e) {
      debugPrint('E2ee self-heal failed: $e');
      return false;
    }).whenComplete(() {
      _healing.remove(roomId);
    });
    return _healing[roomId] = run;
  }

  Future<bool> _healRun(String roomId, String convexId) async {
    if (!active) return false;
    final me = userId();
    final peer = peerOf(roomId);
    final mine = _deviceKeyId;
    if (me == null || peer == null || mine == null) return false;
    final keys = await api.e2eeAccountKeys([me, peer], roomId: roomId);
    if (keys.length < 2 || keys.any((k) => k.forbidden || k.askPublic == null)) {
      return false;
    }
    if (await _externalRejoin(roomId, convexId, mine, _pins(keys))) {
      _healedOk(roomId);
      return true;
    }
    debugPrint('E2ee external rejoin failed, resetting the group');
    // The room may have been reset by the other side already: pick that up
    // before making yet another group.
    final ref = await api.e2eeGroupFor(roomId);
    if (ref != null && ref.groupId != convexId) {
      await _ensureLocalGroup(roomId);
      if (await _mlsId(ref.groupId) != null) {
        _healedOk(roomId);
        return true;
      }
    }
    if (await _createDmGroup(roomId, peer, replaces: ref?.groupId ?? convexId)) {
      _healedOk(roomId);
      return true;
    }
    return false;
  }

  void _healedOk(String roomId) {
    _refs.remove(roomId);
    _failed.clear();
    _membershipCheckedAt.remove(roomId);
  }

  /// Joins [convexId] again from its stored GroupInfo. Our old local state is
  /// dropped first (it is the broken part, and the rejoined group has the same
  /// MLS id). The commit is merged locally BEFORE posting because the server
  /// wants our new leaf index, which only exists after the merge; a rejected
  /// post deletes the half-made group again. One retry on a lost epoch race.
  Future<bool> _externalRejoin(
    String roomId,
    String convexId,
    String mine,
    List<E2eePinnedAsk> pins,
  ) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final info = await api.e2eeGetGroupInfo(convexId);
      if (info == null) return false;
      int? oldLeaf;
      final old = await _mlsId(convexId);
      if (old != null) {
        try {
          for (final m in await e2ee.groupMembers(old)) {
            if (m.isSelf) oldLeaf = m.leafIndex;
          }
        } catch (_) {}
        try {
          await e2ee.deleteGroup(old);
        } catch (e) {
          debugPrint('E2ee dropping the broken group failed: $e');
        }
        _groupIds.remove(convexId);
      }
      Uint8List? joined;
      try {
        final join = await e2ee.externalJoin(groupInfo: info.groupInfo, pins: pins);
        joined = join.groupId;
        final newInfo = join.commit.groupInfo;
        if (newInfo == null) throw StateError('external commit carries no GroupInfo');
        await e2ee.mergePendingCommit(joined);
        final self = (await e2ee.groupMembers(joined)).where((m) => m.isSelf);
        if (self.isEmpty) throw StateError('external join left no own leaf');
        await api.e2eeExternalJoin(
          groupId: convexId,
          epoch: info.epoch,
          deviceKeyId: mine,
          commit: join.commit.commit,
          groupInfo: newInfo,
          leafIndex: self.first.leafIndex,
          removeLeafIndex: oldLeaf,
          resync: oldLeaf == null,
        );
        await _mapGroup(convexId, joined);
        return true;
      } catch (e) {
        debugPrint('E2ee external join failed: $e');
        if (joined != null) {
          try {
            await e2ee.deleteGroup(joined);
          } catch (_) {}
        }
        if (attempt == 0 && E2eeService._isStale(e)) continue;
        return false;
      }
    }
    return false;
  }
}
