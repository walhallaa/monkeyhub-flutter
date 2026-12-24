/**
 * How every reference to a user, and to a room, moves when two accounts merge
 * (docs/design/account-merge.md).
 *
 * Keys are `"<table>.<path>"`, exactly as `schemaRefs` prints them (the same
 * keys as `REFERENCE_RULES`). `accountMergeRules.test.ts` walks the schema and
 * fails when a `v.id("users")` or `v.id("rooms")` has no entry here, an entry
 * names a path that is gone, or an index does not exist. So a table added later
 * cannot be forgotten by a merge: CI stops until somebody decides how it moves.
 *
 * For a user merge `from` is the source account and `to` the survivor; for a
 * room fold (two DMs with the same person) `from` is the absorbed room and `to`
 * the kept one. The rules:
 *
 *   repoint  patch the field from `from` to `to`. `index` finds the rows
 *            (first field is the path).
 *   unique   the same, but `to` may already have the row: `twin` is an index
 *            whose fields, with the path set to `to`, find it. Then `resolve`
 *            decides: `keepTo` deletes the moving row, a combine name merges the
 *            two (see `accountMergeCore.COMBINES`).
 *   drop     delete the rows (device-bound, short-lived, or derived and rebuilt).
 *   walk     no index on the path: a walk step that knows where such rows can
 *            be (the source's rooms, its call peers, its family) rewrites them.
 *            `walk` names that step.
 *   custom   a custom step owns the key (`step`).
 *   ignore   never moved, with the reason (a source that cannot be merged, or a
 *            row that lives for seconds).
 *
 * `pair`: other user fields on the same row. A row that would end up linking
 * the survivor to itself (a friendship between the two accounts, a block, a
 * call favourite) is deleted instead of moved.
 */

export type MergeRule =
  | { rule: "repoint"; index: string; pair?: string[] }
  | { rule: "unique"; index: string; twin: string; resolve: string; pair?: string[] }
  | { rule: "drop"; index: string }
  | { rule: "walk"; walk: WalkName }
  | { rule: "custom"; step: string }
  | { rule: "ignore"; why: string };

/** The walk steps (`accountMergeCore.WALKS`). */
export type WalkName = "rooms" | "callPeers" | "family" | "momentThreads" | "folders";

const STAFF_ONLY = "only a moderator account writes it, and staff accounts cannot be merged";
const SECONDS = "a signal that lives for seconds; the source's sessions are revoked first, so none is in flight";

export const MERGE_RULES: Record<string, MergeRule> = {
  // ── Users ────────────────────────────────────────────────────────────────
  "approvalRequests.childId": { rule: "repoint", index: "by_child_status" },
  "approvalRequests.decidedByGuardianId": { rule: "repoint", index: "by_decider" },
  "approvalRequests.targetUserId": { rule: "repoint", index: "by_target_user", pair: ["childId"] },
  "bananaLedger.otherUserId": { rule: "walk", walk: "family" },
  "bananaLedger.userId": { rule: "repoint", index: "by_user" },
  "bananaRequests.childId": { rule: "repoint", index: "by_child_status" },
  "bananaRequests.decidedBy": { rule: "walk", walk: "family" },
  "bannedIdentities.userId": { rule: "repoint", index: "by_user" },
  "blocks.blockedUserId": { rule: "unique", index: "by_blocked", twin: "by_pair", resolve: "keepTo", pair: ["userId"] },
  "blocks.userId": { rule: "unique", index: "by_user", twin: "by_pair", resolve: "keepTo", pair: ["blockedUserId"] },
  "callFavorites.peerId": { rule: "unique", index: "by_peer", twin: "by_user_peer", resolve: "keepTo", pair: ["userId"] },
  "callFavorites.userId": { rule: "unique", index: "by_user_added", twin: "by_user_peer", resolve: "keepTo", pair: ["peerId"] },
  "callLog.peerId": { rule: "walk", walk: "callPeers" },
  "callLog.userId": { rule: "repoint", index: "by_user_started" },
  "calls.calleeId": { rule: "drop", index: "by_callee" },
  "calls.callerId": { rule: "drop", index: "by_caller" },
  "callSignals.fromUserId": { rule: "drop", index: "by_from" },
  "callSignals.toUserId": { rule: "drop", index: "by_to" },
  "chatFolders.userId": { rule: "custom", step: "folders" },
  "contactKeys.userId": { rule: "drop", index: "by_user" },
  "continueKeys.userId": { rule: "drop", index: "by_user" },
  "deviceEngagement.userId": { rule: "drop", index: "by_user" },
  // E2EE (docs/design/e2ee.html 8.8). The loser's sessions are revoked first, which
  // already tombstoned its devices; the `e2ee` step flags and unlinks its leaves
  // and deletes its devices. Its ASK and wrapped history keys are dropped (a
  // device holding both archive keys re-wraps before the merge, client-side).
  "e2eeAccounts.userId": { rule: "drop", index: "by_user" },
  "e2eeDevices.userId": { rule: "custom", step: "e2ee" },
  "e2eeHistoryKeys.userId": { rule: "drop", index: "by_user_group_epoch" },
  "deviceLoginRequests.approvedByUserId": { rule: "drop", index: "by_approver" },
  "dismissPending.userId": { rule: "unique", index: "by_user", twin: "by_room_user", resolve: "keepTo" },
  "fightSignals.fromUserId": { rule: "ignore", why: SECONDS },
  "fightSignals.toUserId": { rule: "drop", index: "by_to" },
  "friendRequestMessages.userId": { rule: "repoint", index: "by_user" },
  "friendships.friendId": { rule: "unique", index: "by_friend", twin: "by_pair", resolve: "friendship", pair: ["userId"] },
  "friendships.userId": { rule: "unique", index: "by_user", twin: "by_pair", resolve: "friendship", pair: ["friendId"] },
  "gameChallenges.userId": { rule: "repoint", index: "by_user" },
  "gameRecords.userId": { rule: "unique", index: "by_user_game", twin: "by_user_game", resolve: "gameRecord" },
  "gameResults.userId": { rule: "unique", index: "by_user_day_game", twin: "by_user_day_game", resolve: "keepTo" },
  "gameResultYears.userId": { rule: "unique", index: "by_user_game_year", twin: "by_user_game_year", resolve: "gameYear" },
  "groupCallParticipants.userId": { rule: "drop", index: "by_user_status" },
  "groupCalls.joinedUserIds[]": { rule: "walk", walk: "rooms" },
  "groupCalls.pushedTo[]": { rule: "walk", walk: "rooms" },
  "groupCalls.startedBy": { rule: "walk", walk: "rooms" },
  "groupCallSignals.fromUserId": { rule: "ignore", why: SECONDS },
  "groupCallSignals.toUserId": { rule: "drop", index: "by_to_unconsumed" },
  "guardianships.childId": { rule: "unique", index: "by_child", twin: "by_pair", resolve: "keepTo", pair: ["guardianId"] },
  "guardianships.guardianId": { rule: "unique", index: "by_guardian", twin: "by_pair", resolve: "keepTo", pair: ["childId"] },
  "interactionResponses.userId": { rule: "unique", index: "by_user", twin: "by_message_user", resolve: "keepTo" },
  "lifelines.allowanceFrom": { rule: "walk", walk: "family" },
  "lifelines.autoYesFrom": { rule: "walk", walk: "family" },
  "lifelines.userId": { rule: "unique", index: "by_user", twin: "by_user", resolve: "wallet" },
  "matches.createdBy": { rule: "walk", walk: "rooms" },
  "matches.seatRequest.userId": { rule: "walk", walk: "rooms" },
  "matches.seats[].userId": { rule: "walk", walk: "rooms" },
  "matches.turnUserId": { rule: "repoint", index: "by_turn_user_status" },
  "matches.watchers[]": { rule: "walk", walk: "rooms" },
  "matchMoves.userId": { rule: "walk", walk: "rooms" },
  "matchPresence.userId": { rule: "drop", index: "by_user" },
  "mentionInbox.userId": { rule: "unique", index: "by_user_room", twin: "by_message_user", resolve: "keepTo" },
  "messageBookmarks.userId": { rule: "unique", index: "by_user", twin: "by_room_user_message", resolve: "keepTo" },
  "messageInteractions.choices[].respondents[].userId": { rule: "walk", walk: "rooms" },
  "messageInteractions.closedBy": { rule: "walk", walk: "rooms" },
  "messageInteractions.whisperTo[]": { rule: "walk", walk: "rooms" },
  "messageInteractions.createdBy": { rule: "walk", walk: "rooms" },
  "messages.mentions[].userId": { rule: "walk", walk: "rooms" },
  "messages.replyToPreview.senderId": { rule: "walk", walk: "rooms" },
  "messages.userId": { rule: "repoint", index: "by_user" },
  "messages.whisperTo[]": { rule: "walk", walk: "rooms" },
  "mlsLeaves.userId": { rule: "custom", step: "e2ee" },
  "momentCommentReactions.userId": { rule: "unique", index: "by_user", twin: "by_comment_user", resolve: "keepTo" },
  "momentComments.replyToUserId": { rule: "walk", walk: "momentThreads" },
  "momentComments.userId": { rule: "repoint", index: "by_user" },
  "momentReactions.userId": { rule: "unique", index: "by_user", twin: "by_moment_user", resolve: "keepTo" },
  "moments.userId": { rule: "repoint", index: "by_user" },
  "momentViews.viewerId": { rule: "unique", index: "by_viewer", twin: "by_moment_viewer", resolve: "keepTo" },
  "pairingCodes.childId": { rule: "drop", index: "by_child" },
  "pairingCodes.createdByGuardianId": { rule: "drop", index: "by_creator" },
  "pinnedMessages.userId": { rule: "repoint", index: "by_user" },
  "presence.userId": { rule: "drop", index: "by_user" },
  "presenceBeats.userId": { rule: "drop", index: "by_user" },
  "problemReports.reporterId": { rule: "repoint", index: "by_reporter" },
  // The survivor's profile is re-synced from its row when the merge finishes.
  "profiles.userId": { rule: "drop", index: "by_user" },
  "puzzleResults.userId": { rule: "unique", index: "by_user", twin: "by_user_day", resolve: "keepTo" },
  "reactions.userId": { rule: "unique", index: "by_user", twin: "by_message_user", resolve: "keepTo" },
  "receiptMoves.userId": { rule: "drop", index: "by_user" },
  "recordReactions.userId": { rule: "unique", index: "by_user", twin: "by_record_user", resolve: "keepTo" },
  "releaseCodes.childId": { rule: "drop", index: "by_child" },
  "releaseCodes.createdByGuardianId": { rule: "drop", index: "by_creator" },
  "reports.actionedBy": { rule: "ignore", why: STAFF_ONLY },
  "reports.reportedUserId": { rule: "repoint", index: "by_reportedUser" },
  "reports.reporterId": { rule: "repoint", index: "by_reporter" },
  "roomAccess.userId": { rule: "unique", index: "by_user", twin: "by_room_user", resolve: "keepTo" },
  "roomBans.userId": { rule: "unique", index: "by_user", twin: "by_room_user", resolve: "keepTo" },
  "roomChangeRequests.decidedBy": { rule: "repoint", index: "by_decider" },
  "roomChangeRequests.userId": { rule: "repoint", index: "by_user" },
  "roomInvitations.inviteeId": { rule: "unique", index: "by_invitee_status", twin: "by_room_invitee", resolve: "keepTo", pair: ["inviterId"] },
  "roomInvitations.inviterId": { rule: "repoint", index: "by_inviter", pair: ["inviteeId"] },
  "roomInvites.createdBy": { rule: "repoint", index: "by_creator" },
  "roomJoinRequests.decidedBy": { rule: "repoint", index: "by_decider" },
  "roomJoinRequests.userId": { rule: "unique", index: "by_user", twin: "by_room_user", resolve: "keepTo" },
  "roomMembers.userId": { rule: "unique", index: "by_user", twin: "by_room_user", resolve: "membership" },
  "roomReceipts.userId": { rule: "unique", index: "by_user", twin: "by_room_user", resolve: "keepTo" },
  "rooms.createdBy": { rule: "repoint", index: "by_created_by" },
  "rooms.lastEveryoneBy": { rule: "walk", walk: "rooms" },
  "rooms.lastMessageSenderId": { rule: "walk", walk: "rooms" },
  "roomUserState.dmPeerId": { rule: "walk", walk: "rooms" },
  "roomUserState.whisperLast.senderId": { rule: "walk", walk: "rooms" },
  "roomUserState.userId": { rule: "unique", index: "by_user_archived", twin: "by_room_user", resolve: "keepTo" },
  "scheduledMessages.mentionedUserIds[]": { rule: "walk", walk: "rooms" },
  "scheduledMessages.userId": { rule: "repoint", index: "by_user" },
  "scheduledMessages.whisperTo[]": { rule: "walk", walk: "rooms" },
  "sendBuckets.userId": { rule: "drop", index: "by_user" },
  "sessions.userId": { rule: "drop", index: "by_user" },
  "mergeOffers.userId": { rule: "drop", index: "by_user" },
  "mergeOffers.otherUserId": { rule: "ignore", why: "10-minute offer; confirm re-checks both accounts are live, expiry deletes it." },
  "socialIdentities.userId": { rule: "custom", step: "identities" },
  "speakerColors.subjectId": { rule: "unique", index: "by_subject", twin: "by_viewer_room_subject", resolve: "keepTo", pair: ["viewerId"] },
  "speakerColors.viewerId": { rule: "unique", index: "by_viewer_room_subject", twin: "by_viewer_room_subject", resolve: "keepTo", pair: ["subjectId"] },
  "stickerPacks.ownerId": { rule: "repoint", index: "by_owner" },
  "typingIndicators.userId": { rule: "drop", index: "by_user" },
  "typingIndicators.whisperTo[]": { rule: "ignore", why: "a typing row lives for seconds (TTL sweep), and the source's own rows are dropped above" },
  "uploads.userId": { rule: "repoint", index: "by_user" },
  "uploadUsage.userId": { rule: "unique", index: "by_user", twin: "by_user", resolve: "uploadUsage" },
  // Kept exact by the friendships / invitations hooks as those rows move; the
  // source's row is left at zero and goes.
  "userBadgeCounts.userId": { rule: "drop", index: "by_user" },
  "userDevices.userId": { rule: "drop", index: "by_user" },
  "userExpressions.userId": { rule: "unique", index: "by_user", twin: "by_user", resolve: "expressions" },
  "userPushState.userId": { rule: "drop", index: "by_user" },
  // Moved one membership at a time by the `membership` resolver.
  "userRoomCounts.userId": { rule: "drop", index: "by_user" },
  "users.suspendedBy": { rule: "ignore", why: STAFF_ONLY },
  "vanishState.burnWho": { rule: "walk", walk: "rooms" },
  "vanishState.nextWho": { rule: "walk", walk: "rooms" },
  "vanishState.secondUserId": { rule: "walk", walk: "rooms" },
  "vanishState.sideWho": { rule: "walk", walk: "rooms" },
  "vanishState.slowestUserId": { rule: "walk", walk: "rooms" },
  "viewOnceViews.userId": { rule: "unique", index: "by_user", twin: "by_message_user", resolve: "keepTo" },

  // ── Rooms (a DM fold) ────────────────────────────────────────────────────
  "approvalRequests.targetRoomId": { rule: "repoint", index: "by_target_room" },
  "callLog.roomId": { rule: "walk", walk: "callPeers" },
  "calls.roomId": { rule: "repoint", index: "by_room_status" },
  "chatFolders.exclude[]": { rule: "walk", walk: "folders" },
  "chatFolders.include[]": { rule: "walk", walk: "folders" },
  "dismissPending.roomId": { rule: "unique", index: "by_room_user", twin: "by_room_user", resolve: "keepTo" },
  "friendships.roomId": { rule: "repoint", index: "by_room" },
  "gameChallenges.roomId": { rule: "repoint", index: "by_room" },
  "groupCalls.roomId": { rule: "repoint", index: "by_room_status" },
  "interactionResponses.roomId": { rule: "repoint", index: "by_room_user" },
  "matches.roomId": { rule: "repoint", index: "by_room_status" },
  "mentionInbox.roomId": { rule: "repoint", index: "by_room_user" },
  "messageBookmarks.roomId": { rule: "repoint", index: "by_room_user_message" },
  // Deleted-message gaps count against the absorbed room's seqs; the fold marks
  // every member read up to the kept room's new `lastSeq`, so none is needed.
  "messageGaps.roomId": { rule: "drop", index: "by_room_seq" },
  "messageInteractions.roomId": { rule: "repoint", index: "by_room_time" },
  // The folded room's group moves to the kept room as `retired`: its messages
  // keep their mlsGroupId and still decrypt; the kept room's own group stays active.
  "mlsGroups.roomId": { rule: "custom", step: "mlsFold" },
  "messages.roomId": { rule: "custom", step: "foldMessages" },
  "pinnedMessages.roomId": { rule: "repoint", index: "by_room_message" },
  "receiptMoves.roomId": { rule: "drop", index: "by_room_user_kind_at" },
  "reports.roomId": { rule: "custom", step: "reports" },
  "roomAccess.roomId": { rule: "unique", index: "by_room_user", twin: "by_room_user", resolve: "keepTo" },
  "roomBans.roomId": { rule: "unique", index: "by_room_user", twin: "by_room_user", resolve: "keepTo" },
  "roomChangeRequests.roomId": { rule: "repoint", index: "by_room_status" },
  "roomContentCounts.roomId": { rule: "unique", index: "by_room", twin: "by_room", resolve: "contentCounts" },
  "roomInvitations.roomId": { rule: "unique", index: "by_room_invitee", twin: "by_room_invitee", resolve: "keepTo" },
  "roomInvites.roomId": { rule: "repoint", index: "by_room" },
  "roomJoinRequests.roomId": { rule: "unique", index: "by_room_user", twin: "by_room_user", resolve: "keepTo" },
  "roomMembers.roomId": { rule: "unique", index: "by_room_user", twin: "by_room_user", resolve: "membership" },
  "roomReceipts.roomId": { rule: "unique", index: "by_room_user", twin: "by_room_user", resolve: "keepTo" },
  "roomUserState.roomId": { rule: "unique", index: "by_room_user", twin: "by_room_user", resolve: "keepTo" },
  "scheduledMessages.roomId": { rule: "repoint", index: "by_room" },
  "speakerColors.roomId": { rule: "unique", index: "by_room_subject", twin: "by_viewer_room_subject", resolve: "keepTo" },
  "typingIndicators.roomId": { rule: "drop", index: "by_room_user" },
  "vanishState.roomId": { rule: "unique", index: "by_room", twin: "by_room", resolve: "keepTo" },
  "viewOnceViews.roomId": { rule: "repoint", index: "by_room_user" },
};

/**
 * Every string field that LOOKS like an id (its name ends in `Id`, `Ids`,
 * `holderId`), with what it holds. `schemaRefs` cannot see an id inside a
 * string, so the coverage test makes each one a decision: a new field that
 * matches and is not listed fails CI.
 *
 *   user / room   holds that table's id as a string; `handledBy` names the
 *                 merge step that moves it
 *   notAnId       a device id, client id, day key or the like
 *   history       an id kept as a record on purpose (a finished job's target)
 *
 * Room NAMES are not matched by the pattern but hold user ids too
 * (`dm:regular:<a>:<b>`, `dm:secret:…`, legacy `dm:<a>:<b>`, `dm:self:<id>`):
 * the `rooms` collect step renames or folds them. Listed here so the fact has
 * one home.
 */
export const STRING_ID_FIELDS: Record<
  string,
  {
    holds: "user" | "room" | "userOrRoom" | "userKeyed" | "notAnId" | "history" | "secret";
    handledBy?: string;
  }
> = {
  "rooms.name": { holds: "userOrRoom", handledBy: "collect" },
  "contactKeys.key": { holds: "notAnId" }, // sha256 of an email
  "fileRefs.holderId": { holds: "userOrRoom", handledBy: "fileRefs" },
  "reports.targetId": { holds: "userOrRoom", handledBy: "reports" },
  "deletions.targetId": { holds: "history" },
  // `<scope>:<userId>…` counters: the merge's `counters` step deletes the
  // source's; the rest are swept within a day (gcRateBuckets / gcAuthAttempts).
  "rateBuckets.key": { holds: "userKeyed", handledBy: "counters" },
  "authAttempts.key": { holds: "userKeyed", handledBy: "counters" },
  "integrityCounts.counts[].key": { holds: "notAnId" },
  "bannedIdentities.hash": { holds: "secret" },
  "continueKeys.keyHash": { holds: "secret" },
  "deviceLoginRequests.codeHash": { holds: "secret" },
  "pairingCodes.codeHash": { holds: "secret" },
  "releaseCodes.codeHash": { holds: "secret" },
  "rooms.passwordHash": { holds: "secret" },
  "sessions.deviceSecretHash": { holds: "secret" },
  "sessions.tokenHash": { holds: "secret" },
  "users.passwordHash": { holds: "secret" },
  "users.recoveryKeyHash": { holds: "secret" },
  "gameChallenges.dayKey": { holds: "notAnId" },
  "gameRecords.dayKey": { holds: "notAnId" },
  "gameRecords.lastSolvedDayKey": { holds: "notAnId" },
  "gameResults.dayKey": { holds: "notAnId" },
  "gameResultYears.dayKey": { holds: "notAnId" },
  "gameResultYears.firstSolvedDayKey": { holds: "notAnId" },
  "gameResultYears.lastSolvedDayKey": { holds: "notAnId" },
  "moments.dayKey": { holds: "notAnId" },
  "puzzleResults.dayKey": { holds: "notAnId" },
  "users.lastNudgedDayKey": { holds: "notAnId" },
  "deletions.stepId": { holds: "notAnId" },
  "calls.acceptingDeviceId": { holds: "notAnId" },
  "calls.callerDeviceId": { holds: "notAnId" },
  "calls.dismissedDeviceIds[]": { holds: "notAnId" },
  "callSignals.fromDeviceId": { holds: "notAnId" },
  "callSignals.targetDeviceId": { holds: "notAnId" },
  "deviceEngagement.deviceId": { holds: "notAnId" },
  "deviceLoginRequests.requestId": { holds: "notAnId" },
  "fightSignals.fromDeviceId": { holds: "notAnId" },
  "groupCallParticipants.deviceId": { holds: "notAnId" },
  "groupCalls.dismissedDeviceIds[]": { holds: "notAnId" },
  "groupCallSignals.fromDeviceId": { holds: "notAnId" },
  "groupCallSignals.targetDeviceId": { holds: "notAnId" },
  "interactionResponses.choiceId": { holds: "notAnId" },
  "matchMoves.clientMoveId": { holds: "notAnId" },
  "messageInteractions.correctChoiceId": { holds: "notAnId" },
  "messages.albumId": { holds: "notAnId" },
  "messages.clientId": { holds: "notAnId" },
  "pairingCodes.consumedDeviceId": { holds: "notAnId" },
  "problemReports.deviceId": { holds: "notAnId" },
  "releaseCodes.consumedDeviceId": { holds: "notAnId" },
  "scheduledMessages.clientId": { holds: "notAnId" },
  "sessions.deviceId": { holds: "notAnId" },
  "e2eeDevices.deviceId": { holds: "notAnId" },
  "userDevices.deviceId": { holds: "notAnId" },
  "userDevices.pushKey": { holds: "secret" },
  "userPushState.devices[].pushKey": { holds: "secret" },
  "userPushState.devices[].deviceId": { holds: "notAnId" },
  "userPushState.devices[].deviceRowId": { holds: "notAnId" },
};

/**
 * The name pattern `STRING_ID_FIELDS` must cover: ids, and keys/hashes, since
 * a key may embed an id (`rateBuckets.key` = `presence:<userId>`; found after
 * the first production merge, 2026-12-02, which the `Id$` pattern missed).
 */
export const STRING_ID_PATTERN = /(Id|Ids|^key|Key|^hash|Hash)$/;
