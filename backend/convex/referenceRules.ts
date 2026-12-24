/**
 * One rule per reference in the schema.
 *
 * Convex has no foreign keys, so every `v.id(...)` in `schema.ts` is a pointer
 * nothing enforces. This table is the stand-in for `ON DELETE ...`: it says,
 * for each reference path, what must happen to the child when the parent goes.
 * `referenceRules.test.ts` walks the schema (`schemaRefs.ts`) and fails when a
 * path has no entry here, an entry names a path that is gone, or a
 * `cascade`/`setNull` rule has no index to find its rows by.
 *
 * Keys are `"<table>.<path>"`, paths exactly as `schemaRefs` prints them
 * (`replyToPreview.senderId`, `mentions[].userId`).
 *
 * The rules (`rule`) are what SHOULD happen, from section 2 of
 * docs/data-integrity-and-scale-plan-2026-10-22.md. Where today's code does
 * something else, `today` says what; that is Phase 2's worklist. An entry with
 * no `today` is handled as the rule says (as of 2026-10-22, Phase 0 included).
 *
 *   cascade    delete the child with the parent
 *   setNull    unset the field, keep the row
 *   restrict   refuse the parent's deletion while the child exists
 *   history    a dead id is kept on purpose; readers must handle a missing target
 *   ephemeral  short-lived row, swept by a TTL cron, so a dead id has a bounded life
 *   softRef    a documented soft pointer (readers tolerate a missing target)
 *   file       a `_storage` reference, handled by the Phase 3 refcounts; `why`
 *              names who owns the file
 *
 * `index`: the index whose FIRST field is this path, used to find the children
 * of a given parent. `via`: when the path cannot be indexed (arrays, nested
 * fields, or no index worth having), the name of an index on the same table
 * whose first field is a different field the rows are found through (say
 * `roomId`); the cleanup then walks those rows and edits the field.
 */

export type ReferenceRuleKind =
  | "cascade"
  | "setNull"
  | "restrict"
  | "history"
  | "ephemeral"
  | "softRef"
  | "file";

/**
 * How a `file` reference relates to the file's lifetime (docs/data-integrity-phase3-design.md):
 *   ref     strong: the holder owns a `fileRefs` row, and the file is freed with the last one
 *   copy    weak: a borrowed copy of the id with no ref; readers degrade when the file is gone
 *   ledger  the file's own bookkeeping (`uploads`, `fileRefs`), not a use
 */
export type FileHold = "ref" | "copy" | "ledger";

export interface ReferenceRule {
  rule: ReferenceRuleKind;
  /** Required on every `file` rule, and only there. */
  fileHold?: FileHold;
  /** Index on the same table whose first field is the path. */
  index?: string;
  /** Index on the same table (first field is another field) the rows are found through. */
  via?: string;
  /** One line: why this rule. */
  why: string;
  /** Present only when today's code does something other than `rule`. */
  today?: string;
}

export const REFERENCE_RULES: Record<string, ReferenceRule> = {
  // ── approvalRequests ──────────────────────────────────────────────────────
  "approvalRequests.childId": { rule: "cascade", index: "by_child_status", why: "A child's requests are theirs; they go with the account." },
  "approvalRequests.decidedByGuardianId": { rule: "setNull", index: "by_decider", why: "Decided rows are the child's live permissions; only the decider pointer is cleared." },
  "approvalRequests.targetRoomId": { rule: "setNull", index: "by_target_room", why: "Pending asks about a deleted room are deleted; decided ones keep the row, lose the pointer." },
  "approvalRequests.targetUserId": { rule: "cascade", index: "by_target_user", why: "An approval about a person is meaningless once they are gone." },

  // ── blocks ────────────────────────────────────────────────────────────────
  "bannedIdentities.userId": { rule: "softRef", why: "Tags install/email ban rows so lifting a ban removes exactly them; the ban must outlive the deleted user, and nothing reads it as a user." },
  "blocks.blockedUserId": { rule: "cascade", index: "by_blocked", why: "A block on a deleted account has nothing left to block." },
  "blocks.userId": { rule: "cascade", index: "by_user", why: "The blocker's own list." },

  // ── calls ─────────────────────────────────────────────────────────────────
  "calls.calleeId": { rule: "cascade", index: "by_callee", why: "A call row belongs to both ends; deleted with either account." },
  "calls.callerId": { rule: "cascade", index: "by_caller", why: "A call row belongs to both ends; deleted with either account." },
  "calls.roomId": { rule: "ephemeral", index: "by_room_status", why: "Live calls are ended when the room goes; terminal rows are swept by gcTerminalCalls." },

  // ── callSignals ───────────────────────────────────────────────────────────
  "callSignals.callId": { rule: "cascade", index: "by_call", why: "Signals are meaningless without their call; gcTerminalCalls and the user plan delete them." },
  "callSignals.fromUserId": { rule: "cascade", index: "by_from", why: "Short-lived WebRTC signalling; the user plan's generic step sweeps them." },
  "callSignals.toUserId": { rule: "cascade", index: "by_to", why: "Short-lived WebRTC signalling; the user plan's generic step sweeps them." },

  // ── deviceLoginRequests ───────────────────────────────────────────────────
  "deviceLoginRequests.approvedByUserId": { rule: "cascade", index: "by_approver", why: "A QR/code sign-in this user approved; unapproved rows expire on their own." },

  // ── friendRequestMessages ─────────────────────────────────────────────────
  "friendRequestMessages.requestId": { rule: "cascade", index: "by_request", why: "Messages riding on a friend request die with it (clearFriendRequestMessages, Phase 0)." },
  "friendRequestMessages.userId": { rule: "cascade", index: "by_user", why: "The sender's messages go with their account." },

  // ── friendships ───────────────────────────────────────────────────────────
  "friendships.friendId": { rule: "cascade", index: "by_friend", why: "A friendship needs both people." },
  "friendships.roomId": { rule: "setNull", index: "by_room", why: "The DM room can be deleted while the friendship stays; the friendship just loses its pointer." },
  "friendships.userId": { rule: "cascade", index: "by_user", why: "A friendship needs both people." },

  // ── gameChallenges ────────────────────────────────────────────────────────
  "gameChallenges.messageId": { rule: "cascade", index: "by_message", why: "The challenge body is the card's content (purgeChallengeForMessage)." },
  "gameChallenges.roomId": { rule: "cascade", index: "by_room", why: "Room teardown (purgeChallengesForRoom)." },
  "gameChallenges.userId": { rule: "cascade", index: "by_user", why: "Challenges a user sent go with the account (purgeChallengesOfUser)." },

  // ── gameRecords / gameResults ─────────────────────────────────────────────
  "gameRecords.userId": { rule: "cascade", index: "by_user_game", why: "All-time records are the user's own (user plan, `records` step)." },
  "gameResultYears.userId": { rule: "cascade", index: "by_user_game_year", why: "Yearly rollup of the user's own old daily results (retention.foldOldResults)." },
  "gameResults.userId": { rule: "cascade", index: "by_user_day_game", why: "Daily results are the user's own; retention policy is a separate decision (plan section 7)." },

  // ── call history ──────────────────────────────────────────────────────────
  // ── chat folders ──────────────────────────────────────────────────────────
  "chatFolders.userId": { rule: "cascade", index: "by_user_order", why: "A person's chat folders go with their account." },
  "chatFolders.include[]": { rule: "softRef", why: "Rooms the user put in a folder; the app skips ids it is not a member of, and drops them from its next save." },
  "chatFolders.exclude[]": { rule: "softRef", why: "Rooms the user kept out of a folder; the app skips ids it is not a member of, and drops them from its next save." },

  "contactKeys.userId": { rule: "cascade", index: "by_user", why: "The opt-in to being found by email goes with the account." },
  "callFavorites.userId": { rule: "cascade", index: "by_user_added", why: "A person's favourites go with their account." },
  "callFavorites.peerId": { rule: "cascade", index: "by_peer", why: "A deleted account is nobody's favourite any more; a pinned circle for a gone person cannot be called." },
  "callLog.userId": { rule: "cascade", index: "by_user_started", why: "A person's call history goes with their account." },
  "callLog.peerId": { rule: "history", why: "The other end, shown as a name the client resolves; a deleted account reads as a deleted user." },
  "callLog.roomId": { rule: "history", why: "Room deletion leaves the history; the Calls tab shows 'Deleted chat'." },
  "callLog.callId": { rule: "softRef", why: "Back-pointer to a calls row that gcTerminalCalls reaps a day later; nothing joins through it after that." },
  "callLog.groupCallId": { rule: "softRef", why: "Back-pointer to a groupCalls row that gcTerminalGroupCalls reaps a day later; nothing joins through it after that." },
  "calls.messageId": { rule: "softRef", why: "The call bubble; a deleted or expired message is simply skipped when the call settles." },
  "groupCalls.messageId": { rule: "softRef", why: "The call bubble; a deleted or expired message is simply skipped when the call settles." },

  // ── groupCalls and friends ────────────────────────────────────────────────
  "groupCallParticipants.groupCallId": { rule: "cascade", index: "by_call", why: "gcTerminalGroupCalls deletes participants with the call." },
  "groupCallParticipants.userId": { rule: "cascade", index: "by_user_status", why: "Roster rows go with the account." },
  "groupCalls.joinedUserIds[]": { rule: "ephemeral", why: "Derived roster snapshot (syncJoined); the call row is swept after it ends." },
  "groupCalls.aloneJobId": { rule: "softRef", why: "A scheduler job id (the huddle alone timeout); cancelling a gone job is a no-op." },
  "groupCalls.pushedTo[]": { rule: "ephemeral", why: "Huddle push audience, kept only to withdraw the push when the huddle ends; the call row is swept after it ends." },
  "groupCalls.roomId": { rule: "ephemeral", index: "by_room_status", why: "Live calls are ended when the room goes (endGroupCallsInRoom); terminal rows are swept by gcTerminalGroupCalls." },
  "groupCalls.startedBy": { rule: "ephemeral", why: "Attribution on a row that gcTerminalGroupCalls reaps; nothing reads it for authorization." },
  "groupCallSignals.fromUserId": { rule: "ephemeral", why: "Pair signalling, swept with the call and by gcConsumedGroupSignals; no index by design." },
  "groupCallSignals.groupCallId": { rule: "cascade", index: "by_call", why: "Signals are meaningless without their call." },
  "groupCallSignals.toUserId": { rule: "cascade", index: "by_to_unconsumed", why: "Short-lived signalling addressed to the user." },

  // ── guardianships ─────────────────────────────────────────────────────────
  "guardianships.childId": { rule: "cascade", index: "by_child", why: "A child's links go with the child." },
  "guardianships.guardianId": { rule: "restrict", index: "by_guardian", why: "Refuse (LAST_GUARDIAN) while this user is any child's only guardian; otherwise the link is removed." },

  // ── interactions ──────────────────────────────────────────────────────────
  "integrityCounts.runId": { rule: "ephemeral", index: "by_run_table", why: "Counter rows of an integrity scan run; the run row is the only parent and nothing deletes either yet." },
  "interactionResponses.messageId": { rule: "cascade", index: "by_message_user", why: "Answers die with the poll message (purgeInteraction)." },
  "interactionResponses.roomId": { rule: "cascade", index: "by_room_user", why: "Room teardown." },
  "interactionResponses.userId": { rule: "cascade", index: "by_user", why: "A person's votes go with their account; tallies are recounted on the next write." },
  "messageInteractions.choices[].respondents[].userId": { rule: "softRef", why: "Denormalized tally derived from interactionResponses; `recount` rebuilds it on the next write.", today: "dead ids stay in the tally until somebody next writes to the poll (accepted in the user plan)" },
  "messageInteractions.closedBy": { rule: "history", why: "Who closed the poll; attribution only." },
  "messageInteractions.createdBy": { rule: "cascade", via: "by_message", why: "The poll body is the author's message, which the user plan deletes (removeMessageBounded takes the poll body with it)." },
  "messageInteractions.whisperTo[]": { rule: "softRef", why: "Copy of the poll message's whisper list (it goes with the message); a dead id is harmless." },
  "messageInteractions.messageId": { rule: "cascade", index: "by_message", why: "The body of the poll message." },
  "messageInteractions.roomId": { rule: "cascade", index: "by_room_time", why: "Room teardown." },

  // ── matches ───────────────────────────────────────────────────────────────
  "matches.createdBy": { rule: "history", why: "Who opened the game; finished games outlive their creator in surviving rooms." },
  "matches.messageId": { rule: "cascade", index: "by_message", why: "The game goes with its card (purgeMatchForMessage)." },
  "matches.roomId": { rule: "cascade", index: "by_room_status", why: "Room plan, `matches` step." },
  "matches.seatRequest.userId": { rule: "setNull", via: "by_room_status", why: "A pending seat request; cleared when the requester leaves (leaveMatchesInRoom)." },
  "matches.seats[].userId": { rule: "history", why: "Seat snapshot with the player's name; open games forfeit the seat, finished ones keep the id." },
  "matches.turnUserId": { rule: "setNull", index: "by_turn_user_status", why: "Cleared when the game finishes or the seat is forfeited." },
  "matches.watchers[]": { rule: "setNull", via: "by_room_status", why: "Live viewers; cleared when the match finishes (finishMatch), and re-derived from fresh heartbeats by the liveness job while it is open, so a dead id lives only in an open game for one pass." },
  "matchHidden.matchId": { rule: "cascade", index: "by_match", why: "Party-game secrets die with the match (eraseMatch, or the `match` job)." },
  "matchMoves.matchId": { rule: "cascade", index: "by_match_seq", why: "Move history dies with the match (eraseMatch, or the `match` job)." },
  "matchMoves.messageId": { rule: "setNull", index: "by_message", why: "A move's bubble can be deleted while the match lives; takeback already clears it." },
  "matchMoves.userId": { rule: "history", why: "Who played the move; moves are deleted with their match." },
  "fightSignals.matchId": { rule: "cascade", index: "by_match_to", why: "WebRTC signalling for one fight; deleted on consume, the rest with the match (eraseMatch / the match job)." },
  "fightSignals.fromUserId": { rule: "ephemeral", why: "Pair signalling, deleted when the recipient consumes it and with the match; no index by design." },
  "fightSignals.toUserId": { rule: "cascade", index: "by_to", why: "Short-lived signalling addressed to the user; the user plan's generic step sweeps leftovers." },
  "matchPresence.matchId": { rule: "cascade", index: "by_match_user", why: "Heartbeats die with the match (eraseMatch, or the `match` job)." },
  "matchPresence.userId": { rule: "cascade", index: "by_user", why: "A leaving or deleted player's heartbeat row has no use; leaveMatchesInRoom (leave, kick, account deletion) removes their row on the room's OPEN games (bounded by the room's open matches and by_match_user); rows on finished games go with the match (retention / eraseMatch) or with the account deletion cascade over by_user." },

  // ── bookmarks, pins ───────────────────────────────────────────────────────
  "messageBookmarks.messageId": { rule: "cascade", index: "by_message", why: "removeMessageImmediate (capped) and the `message` job." },
  "messageBookmarks.roomId": { rule: "cascade", index: "by_room_user_message", why: "Room teardown." },
  "messageBookmarks.userId": { rule: "cascade", index: "by_user", why: "Private marks die with the account (and on leaving a room)." },
  "mentionInbox.messageId": { rule: "cascade", index: "by_message_user", why: "A mention of a deleted message has nothing to jump to; pendingForRoom also skips it until the `message` job runs." },
  "mentionInbox.roomId": { rule: "cascade", index: "by_room_user", why: "Room teardown (and leaving a room, purgeMentionsForMember)." },
  "mentionInbox.userId": { rule: "cascade", index: "by_user_room", why: "A reader's unseen-mention stack dies with the account." },
  "pinnedMessages.messageId": { rule: "cascade", index: "by_message", why: "removeMessageImmediate (capped) and the `message` job." },
  "pinnedMessages.roomId": { rule: "cascade", index: "by_room_message", why: "Room teardown." },
  "pinnedMessages.userId": { rule: "cascade", index: "by_user", why: "A pin survives its author leaving a room, but not the account (a dead id would be a broken reference)." },

  // ── messages ──────────────────────────────────────────────────────────────
  "messages.gameMove.matchId": { rule: "softRef", why: "Move bubbles are removed with their match (purgeMatchForMessage reads matchMoves.messageId); a bubble that outlives it opens nothing." },
  "messages.mediaStorageId": { rule: "file", fileHold: "ref", index: "by_media", why: "Owner: the message; shared by forwards, so released only when no other message uses it (releaseMessageBlobs)." },
  "messages.mentions[].userId": { rule: "history", why: "Frozen with a username snapshot on purpose (it matches the typed text)." },
  "messages.moderationCard.reportId": { rule: "softRef", why: "Card points at a report that expires after 24 months, as does the card's evidence room.", today: "users.gcExpiredReports deletes reports at about 24 months and gcExpiredEvidence expires the card evidence on roughly the same schedule, so a card can outlive its report; then moderationAct throws REPORT_NOT_FOUND and staff see the generic failure toast. Nothing else reads reportId" },
  "messages.posterStorageId": { rule: "file", fileHold: "ref", index: "by_poster", why: "Owner: the message (video poster frame); checked against its own by_poster index." },
  "messages.replyToId": { rule: "softRef", index: "by_replyTo", why: "Documented soft reference; the preview shows 'deleted' and readers cope." },
  "messages.replyToPreview.mediaStorageId": { rule: "file", fileHold: "copy", why: "Owner: the parent message (borrowed copy); must only be dropped when the file is actually gone." },
  "messages.replyToPreview.senderId": { rule: "history", why: "Copy of the parent's sender; an old quote keeps naming them." },
  "messages.replyToPreview.stickerStorageId": { rule: "file", fileHold: "copy", why: "Owner: the sticker row (borrowed copy); cleared when the sticker file is deleted.", today: "verified: a copy with no file ref; it dangles when account deletion force-deletes a personal sticker's file (deliberate, privacy), and reads then resolve no URL so the quote shows its text only. Nothing clears it (no index to find the replies by file). Official art is permanent and never dangles" },
  "messages.roomId": { rule: "cascade", index: "by_room_time", why: "Room plan, `messages` step." },
  "messages.rootId": { rule: "softRef", index: "by_root_time", why: "Thread root; documented soft reference like replyToId." },
  "messages.stickerId": { rule: "softRef", why: "Stickers are tombstoned, never hard-deleted, so a sent sticker resolves to 'unavailable'." },
  "messages.stickerStorageId": { rule: "file", fileHold: "ref", why: "Owner: the sticker row (borrowed copy).", today: "verified: a sent personal sticker holds a shared file ref, so deleting the sticker (soft) keeps the art alive for messages already sent; deleting the OWNER'S ACCOUNT force-deletes the file anyway, leaving the id dangling (accepted on privacy grounds, Phase 0 item 7). Official pack art is permanent and never ref'd" },
  "messages.userId": { rule: "cascade", index: "by_user", why: "User plan, `messages` step." },
  "messages.whisperTo[]": { rule: "softRef", why: "The people a whisper was sent to, fixed at send. A deleted id is harmless (nobody signs in as it); the message goes with its room or author. Account merge repoints it." },

  // ── moments ───────────────────────────────────────────────────────────────
  "momentCommentReactions.commentId": { rule: "cascade", index: "by_comment", why: "deleteCommentCore, or the `comment` job." },
  "momentCommentReactions.momentId": { rule: "cascade", index: "by_moment", why: "deleteMomentCore, or the `moment` job." },
  "momentCommentReactions.userId": { rule: "cascade", index: "by_user", why: "User plan, `comments` step (deleteCommentCore)." },
  "momentComments.momentId": { rule: "cascade", index: "by_moment_created", why: "deleteMomentCore, or the `moment` job." },
  "momentComments.parentId": { rule: "cascade", index: "by_parent", why: "Replies hang off their root (deleteCommentCore, or the `comment` job)." },
  "momentComments.replyToUserId": { rule: "history", why: "Who a reply answers; a deleted account still reads as a deleted user (name resolved from profiles)." },
  "momentComments.stickerId": { rule: "softRef", why: "Tombstoned stickers resolve to 'unavailable'." },
  "momentComments.stickerStorageId": { rule: "file", fileHold: "ref", why: "Owner: the sticker row (borrowed copy).", today: "verified: same as messages.stickerStorageId: a shared ref keeps the art alive after a soft delete; the owner's account deletion force-deletes the file and the id dangles (accepted, privacy)" },
  "momentComments.userId": { rule: "cascade", index: "by_user", why: "User plan, `comments` step (deleteCommentCore)." },
  "momentReactions.momentId": { rule: "cascade", index: "by_moment", why: "deleteMomentCore (feed.remove and the user plan)." },
  "momentReactions.userId": { rule: "cascade", index: "by_user", why: "A person's reactions go with their account." },
  "moments.mediaStorageId": { rule: "file", fileHold: "ref", index: "by_media", why: "Owner: the moment; refcounted across moments." },
  "moments.posterStorageId": { rule: "file", fileHold: "ref", index: "by_poster", why: "Owner: the moment; checked against its own by_poster index." },
  "moments.userId": { rule: "cascade", index: "by_user", why: "A person's moments, with children first, go with the account." },
  "momentViews.momentId": { rule: "cascade", index: "by_moment_viewer", why: "deleteMomentCore; views of a moment expired for 7 days are swept (retention.gcMomentViews)." },
  "momentViews.viewerId": { rule: "cascade", index: "by_viewer", why: "A viewer's footprints go with their account." },

  // ── family codes ──────────────────────────────────────────────────────────
  "pairingCodes.childId": { rule: "cascade", index: "by_child", why: "Codes minted for a child go with the child." },
  "pairingCodes.createdByGuardianId": { rule: "cascade", index: "by_creator", why: "A code outlives neither its creator nor its 5-minute life." },
  "releaseCodes.childId": { rule: "cascade", index: "by_child", why: "Codes minted for a child go with the child." },
  "releaseCodes.createdByGuardianId": { rule: "cascade", index: "by_creator", why: "A code outlives neither its creator nor its life." },

  // ── continue keys ───────────────────────────────────────────────────────
  "continueKeys.userId": { rule: "cascade", index: "by_user", why: "A synced \"continue as\" key is a credential for its account and dies with it." },

  // ── profiles ──────────────────────────────────────────────────────────────
  "profiles.userId": { rule: "history", why: "Kept as a tombstone (deleted: true, name and username emptied) so old rows still resolve to \"deleted user\"." },
  "profiles.avatarStorageId": { rule: "file", fileHold: "copy", why: "Owner: users.avatarStorageId (borrowed copy, kept current by profilesCore.syncProfile); cleared by tombstoneProfile." },

  // ── presence ──────────────────────────────────────────────────────────────
  "presence.userId": { rule: "cascade", index: "by_user", why: "A person's status goes with their account (presenceCore.clearPresence)." },
  "presenceBeats.userId": { rule: "cascade", index: "by_user", why: "A person's liveness beat goes with their account (presenceCore.clearPresence)." },
  "deviceEngagement.userId": { rule: "cascade", index: "by_user", why: "Which device a person is chatting on goes with their account (engagement.ts)." },

  // ── reports ───────────────────────────────────────────────────────────────
  "problemReports.messageId": { rule: "history", why: "Never read; the delivered message lives in the log room. Plan suggests dropping the field.", today: "7 dangling test rows; deleted by the 90-day retention on 2026-11-06" },
  "problemReports.reporterId": { rule: "setNull", index: "by_reporter", why: "The row is the device rate-limit ledger, so it is tombstoned, not deleted." },
  "reports.actionedBy": { rule: "history", why: "Moderation record; 24-month retention." },
  "reports.cardMessageId": { rule: "history", why: "Moderation evidence; 24-month retention." },
  "reports.evidenceMediaStorageId": { rule: "file", fileHold: "ref", why: "Owner: the report; its own ref keeps the reported media alive past the content, released when the report expires (users.gcExpiredReports)." },
  "reports.evidencePosterStorageId": { rule: "file", fileHold: "ref", why: "Owner: the report (video poster frame); released with the media." },
  "reports.messageId": { rule: "history", why: "Moderation evidence; the content is snapshotted onto the report (evidence, evidenceMediaStorageId) so it survives the message." },
  "reports.reportedUserId": { rule: "history", index: "by_reportedUser", why: "A report must outlive the person reported (24-month retention)." },
  "reports.reporterId": { rule: "setNull", index: "by_reporter", why: "A report outlives its author; the author is tombstoned." },
  "reports.roomId": { rule: "history", why: "Moderation record; readers must handle a missing room." },

  // ── puzzles, records ──────────────────────────────────────────────────────
  "puzzleResults.userId": { rule: "cascade", index: "by_user_day", why: "Daily results are the user's own; retention policy is a separate decision (plan section 7)." },
  "lifelines.userId": { rule: "cascade", index: "by_user", why: "The rewarded-ad wallet is the user's own (one row); generic step." },
  "lifelines.allowanceFrom": { rule: "history", why: "The guardian who pays the weekly allowance; a deleted guardian simply stops paying (readers check the guardianship)." },
  "lifelines.autoYesFrom": { rule: "history", why: "The guardian whose auto-yes budget applies; a deleted guardian simply stops approving (readers check the guardianship)." },
  "bananaLedger.userId": { rule: "cascade", index: "by_user", why: "A person's banana history goes with their account; generic step." },
  "bananaLedger.otherUserId": { rule: "history", why: "The other side of a gift or guardian payment; attribution only, a deleted account reads as deleted." },
  "bananaRequests.childId": { rule: "cascade", index: "by_child_status", why: "A child's banana asks are theirs; generic step." },
  "bananaRequests.decidedBy": { rule: "history", why: "The guardian who answered; attribution only." },
  "reactions.messageId": { rule: "cascade", index: "by_message", why: "removeMessageImmediate (capped) and the `message` job." },
  "reactions.userId": { rule: "cascade", index: "by_user", why: "Reactions left on other people's messages go with the account." },
  "recordReactions.recordId": { rule: "cascade", index: "by_record_user", why: "Reactions die with the record (user plan, `records` step)." },
  "recordReactions.userId": { rule: "cascade", index: "by_user", why: "User plan, `records` step." },

  // ── rooms and membership ──────────────────────────────────────────────────
  "receiptMoves.roomId": { rule: "cascade", index: "by_room_user_kind_at", why: "Room teardown; the move history of a deleted room means nothing." },
  "receiptMoves.userId": { rule: "cascade", index: "by_user", why: "A deleted account's receipt history goes with it." },
  "roomUserState.roomId": { rule: "cascade", index: "by_room_user", why: "Room teardown (generic step); a member's private cursor in a deleted room means nothing." },
  "roomUserState.userId": { rule: "cascade", index: "by_user_archived", why: "A deleted account's per-room state goes with it (generic step; removeMembership and the memberships step delete the row at leave time)." },
  "roomUserState.whisperLast.messageId": { rule: "softRef", why: "The newest whisper this member can see, for the chat-list preview; a deleted whisper recomputes it (messages.recomputeWhisperLast) and a dangling id is only ever read as a preview line." },
  "roomUserState.whisperLast.senderId": { rule: "softRef", why: "Who sent that whisper, for the preview's sender name; the profile lookup tolerates a gone user." },
  "roomUserState.dmPeerId": { rule: "softRef", why: "A DM's other member, kept so the chat list needs no member scan. The DM is torn down with either account; a stale id is only read as 'the other person' and the profile lookup tolerates a gone user." },
  "roomReceipts.roomId": { rule: "cascade", index: "by_room_user", why: "Room teardown (generic step); the public cursors of a deleted room mean nothing." },
  "roomReceipts.userId": { rule: "cascade", index: "by_user", why: "A deleted account's cursors go with it (generic step; removeMembership and the memberships step delete the row at leave time)." },
  "messageGaps.roomId": { rule: "cascade", index: "by_room_seq", why: "Room teardown (generic step); the holes of a deleted room's sequence mean nothing." },
  "dismissPending.roomId": { rule: "cascade", index: "by_room_user", why: "A debounce row for a deleted room means nothing." },
  "dismissPending.userId": { rule: "cascade", index: "by_user", why: "Ephemeral debounce row; goes with the account." },
  "sendBuckets.userId": { rule: "cascade", index: "by_user", why: "A deleted account's send counters go with it." },
  "roomAccess.roomId": { rule: "cascade", index: "by_room_user", why: "revokeAllRoomAccess on teardown." },
  "roomAccess.userId": { rule: "cascade", index: "by_user", why: "revokeUserRoomAccess on account deletion." },
  "roomBans.roomId": { rule: "cascade", index: "by_room_user", why: "A ban on a deleted room means nothing." },
  "roomBans.userId": { rule: "cascade", index: "by_user", why: "A deleted account's bans go with it; expired bans are swept via by_until." },
  "roomChangeRequests.decidedBy": { rule: "setNull", index: "by_decider", why: "Other people's request history is kept; only the decider pointer is cleared." },
  "userBadgeCounts.userId": { rule: "cascade", index: "by_user", why: "Derived badge counts (userDerivedCore.ts) die with the account; generic step." },
  "userPushState.userId": { rule: "cascade", index: "by_user", why: "Derived push targets (userDerivedCore.ts) die with the account; generic step." },
  "roomContentCounts.roomId": { rule: "cascade", index: "by_room", why: "The shared-content counter (contentCounts.ts) dies with the room; generic step." },
  "roomChangeRequests.roomId": { rule: "cascade", index: "by_room_status", why: "Room teardown, every status." },
  "roomChangeRequests.storageId": { rule: "file", fileHold: "ref", index: "by_storage", why: "Owner: the request while pending; an approved row's file is the room's avatar (rooms.avatarStorageId owns it), so the field must be cleared on release." },
  "roomChangeRequests.userId": { rule: "cascade", index: "by_user", why: "A person's suggestions go with their account (pending files released)." },
  "roomInvitations.inviteeId": { rule: "cascade", index: "by_invitee_status", why: "An invite nobody can answer." },
  "roomInvitations.inviterId": { rule: "cascade", index: "by_inviter", why: "Would show a deleted person's name to the invitee." },
  "roomInvitations.roomId": { rule: "cascade", index: "by_room_invitee", why: "Room teardown." },
  "roomInvites.createdBy": { rule: "cascade", index: "by_creator", why: "A live join link must not outlive its creator." },
  "roomInvites.roomId": { rule: "cascade", index: "by_room", why: "A link to a deleted room crashes the join screen." },
  "roomJoinRequests.decidedBy": { rule: "setNull", index: "by_decider", why: "Other people's request history is kept; only the decider pointer is cleared." },
  "roomJoinRequests.inviteId": { rule: "setNull", index: "by_invite", why: "The request survives its link being rotated or its creator leaving." },
  "roomJoinRequests.roomId": { rule: "cascade", index: "by_room_status", why: "Room teardown." },
  "roomJoinRequests.userId": { rule: "cascade", index: "by_user", why: "A person's requests go with their account." },
  "roomMembers.roomId": { rule: "cascade", index: "by_room_user", why: "Room plan, `members` step; the orphan cron is the backstop." },
  "roomMembers.userId": { rule: "cascade", index: "by_user", why: "Account deletion walks every membership (removing owners and emptied rooms)." },
  "rooms.avatarStorageId": { rule: "file", fileHold: "ref", index: "by_avatar", why: "Owner: the room; each system room holds its own file (systemAvatars.apply), released through releaseRowFiles." },
  "rooms.createdBy": { rule: "history", why: "Required attribution; the owner SEAT is roomMembers.role, and ensureOwner re-points createdBy when it re-seats.", today: "account deletion re-points it to the current owner seat (user plan, `memberships` for rooms they were in, `createdRooms` for rooms they had left); a room with no owner seat keeps the dead id because the field is required" },
  "rooms.lastEveryoneBy": { rule: "softRef", why: "Sender of the room's newest @everyone message, only compared with the viewer for the instant mention marker (unread.ts); a deleted sender just means it is never the viewer." },
  "rooms.lastMessageSenderId": { rule: "softRef", why: "Denormalized from the newest message; repaired when that message is deleted (removeMessageImmediate)." },
  "scheduledMessages.jobId": { rule: "ephemeral", why: "Points at the scheduler's `_scheduled_functions`; dropJob cancels it whenever the row goes, and it is gone once fired." },
  "scheduledMessages.mediaStorageId": { rule: "file", fileHold: "ref", why: "Owner: the scheduled row (a queued photo) until it is sent; a failed row is deleted after 30 days and releases it (retention.gcFailedScheduled)." },
  "scheduledMessages.mentionedUserIds[]": { rule: "history", why: "Re-validated at send time; a dead id is simply dropped.", today: "verified: at release resolveMentions drops any id that is no longer a member or whose account is gone, and any whose @handle is not in the text; the message goes out with the rest" },
  "scheduledMessages.replyToId": { rule: "softRef", why: "Parent may vanish before sending; the send goes out as a plain message.", today: "verified: a reply to a deleted parent goes out as a plain message (no replyToId, no preview); the sender is not told the tether was lost (accepted)" },
  "scheduledMessages.roomId": { rule: "cascade", index: "by_room_user_due", why: "purgeScheduledForRoom (also on leave, via purgeScheduledForRoomUser)." },
  "scheduledMessages.userId": { rule: "cascade", index: "by_user", why: "purgeScheduledForUser (cancels the job, releases the photo)." },
  "scheduledMessages.whisperTo[]": { rule: "softRef", why: "A scheduled whisper's list; re-validated by the whisper guard at release, so a member who left or a dead id fails the release like any other refused send." },
  "sessions.userId": { rule: "cascade", index: "by_user", why: "A session for a deleted account must not outlive it.", today: "revoked at purge and deleted later by gcRevokedSessions (800 a day), so rows keep a dead id until then, by design" },
  "mergeOffers.userId": { rule: "cascade", index: "by_user", why: "A pending merge offer is the account's own; it dies with it." },
  "mergeOffers.otherUserId": { rule: "ephemeral", why: "Lives OFFER_TTL_MS (10 minutes) and is deleted by its expiry job; confirm re-checks the other account is live." },
  "socialIdentities.userId": { rule: "cascade", index: "by_user", why: "An orphan identity would sign people into a ghost account." },
  "speakerColors.roomId": { rule: "cascade", index: "by_room_subject", why: "Room plan, generic step." },
  "speakerColors.subjectId": { rule: "cascade", index: "by_subject", why: "purgeSpeakerColorsForUser / ForMember." },
  "speakerColors.viewerId": { rule: "cascade", index: "by_viewer_room_subject", why: "purgeSpeakerColorsForUser / ForMember." },

  // ── stickers, expressions ─────────────────────────────────────────────────
  "stickerPacks.coverStorageId": { rule: "file", fileHold: "copy", why: "Owner: stickers.storageId of the pack's first live sticker (borrowed copy for packList); refreshPackSummary re-points it when stickers are added or retired." },
  "stickerPacks.ownerId": { rule: "setNull", index: "by_owner", why: "The pack is tombstoned, not deleted, so existing uses still resolve (purgeUserExpressions)." },
  "stickers.packId": { rule: "cascade", index: "by_pack_order", why: "Stickers belong to their pack; packs are never hard-deleted today, so this has no deleting path." },
  "stickers.storageId": { rule: "file", fileHold: "ref", why: "Owner: the sticker row. Official art stays; a personal sticker's file goes with its owner and the row is tombstoned.", today: "verified: soft delete (deletePersonalSticker) releases the sticker's own ref and the file lives while any message or comment holds a ref, then the reaper frees it; account deletion force-deletes a personal sticker's file and tombstones the row (Phase 0 chose delete for privacy over the plan's always-tombstone). Official art is permanent" },
  "userExpressions.favorites[].stickerId": { rule: "softRef", why: "Recents/favourites are snapshots; the picker filters missing stickers on read.", today: "verified: the server checks only the shape of a ref when saving, never that the sticker exists; expressions.state filters personal entries whose sticker row is missing or soft-deleted on every read (official and KLIPY entries are not looked up; official rows are never deleted)" },
  "userExpressions.favorites[].storageId": { rule: "file", fileHold: "copy", why: "Owner: the sticker row (borrowed copy in a snapshot)." },
  "userExpressions.installedPackIds[]": { rule: "softRef", why: "A pack id the user installed; readers skip packs that no longer list." },
  "userExpressions.recents[].stickerId": { rule: "softRef", why: "Recents/favourites are snapshots; the picker filters missing stickers on read.", today: "verified: the server checks only the shape of a ref when saving, never that the sticker exists; expressions.state filters personal entries whose sticker row is missing or soft-deleted on every read (official and KLIPY entries are not looked up; official rows are never deleted)" },
  "userExpressions.recents[].storageId": { rule: "file", fileHold: "copy", why: "Owner: the sticker row (borrowed copy in a snapshot)." },
  "userExpressions.userId": { rule: "cascade", index: "by_user", why: "User plan, `expressions` step." },
  "userRoomCounts.userId": { rule: "cascade", index: "by_user", why: "The per-user room counter (roomCounts.ts) dies with the account; generic step, after memberships." },

  // ── typing, uploads, users ────────────────────────────────────────────────
  "typingIndicators.whisperTo[]": { rule: "softRef", why: "Who may see a whispering indicator; the row lives seconds (TTL sweep), so a dead id has a bounded life." },
  "typingIndicators.roomId": { rule: "cascade", index: "by_room_user", why: "Room teardown (should also go when the user leaves the room)." },
  "typingIndicators.userId": { rule: "cascade", index: "by_user", why: "Account deletion." },
  "fileRefs.storageId": { rule: "file", fileHold: "ledger", index: "by_file_holder", why: "Owner: the ref row IS one use of the file; deleted with its holder (releaseFile), dead ones by repairRefs." },
  "uploads.storageId": { rule: "file", fileHold: "ledger", index: "by_storage", why: "Owner: the ledger row IS the file's record; deleted with the file (releaseLedger)." },
  "uploads.userId": { rule: "setNull", index: "by_user", why: "A file can outlive its uploader (a room photo they set); the ledger row stays, ownerless." },
  "uploadUsage.userId": { rule: "cascade", index: "by_user", why: "The per-user byte counter has no meaning without the user." },
  "userDevices.userId": { rule: "cascade", index: "by_user", why: "Left behind, these keep waking a phone for a dead account." },
  "users.avatarStorageId": { rule: "file", fileHold: "ref", why: "Owner: the user row; the old file is deleted on change and copies are moved (repointAvatarCopies)." },
  "users.suspendedBy": { rule: "history", why: "Which moderator suspended; never read as live." },
  "vanishState.burnJobId": { rule: "softRef", why: "A scheduler job id; the room step cancels it and cancelling a gone job is a no-op." },
  "vanishState.burnWho": { rule: "softRef", why: "Names whose own messages the pending burn covers; a missing user just matches no message." },
  "vanishState.deadlineJobId": { rule: "softRef", why: "A scheduler job id; the room step cancels it and cancelling a gone job is a no-op." },
  "vanishState.nextWho": { rule: "softRef", why: "Same as burnWho, for the queued burn." },
  "vanishState.roomId": { rule: "cascade", index: "by_room", why: "Room teardown (roomSteps `vanish`, which also cancels the two job ids)." },
  "vanishState.secondUserId": { rule: "softRef", why: "Cache of the second-lowest reader; a missing user just forces a recompute." },
  "vanishState.slowestUserId": { rule: "softRef", why: "Cache of the lowest reader; a missing user just forces a recompute." },
  "vanishState.sideWho": { rule: "softRef", why: "Whose own-messages scan `sideDone` belongs to; a missing user just restarts the scan." },
  "viewOnceViews.messageId": { rule: "cascade", index: "by_message", why: "purgeViewOnceViews." },
  "viewOnceViews.roomId": { rule: "cascade", index: "by_room_user", why: "Room teardown." },
  "viewOnceViews.userId": { rule: "cascade", index: "by_user", why: "A viewer's ledger rows go with their account." },

  // ── E2EE (docs/design/e2ee.html section 7.1) ───────────────────────────────
  "e2eeAccounts.userId": { rule: "cascade", index: "by_user", why: "One signing key per person; it goes with the account (user plan, generic)." },
  "e2eeDevices.userId": { rule: "cascade", index: "by_user_device", why: "User plan `e2ee` step: leaves are flagged removalPending and unlinked first, key packages and welcomes deleted, then the device." },
  "e2eeHistoryKeys.groupId": { rule: "cascade", index: "by_group", why: "Group teardown (`mlsGroups` step and purgeMlsGroup)." },
  "e2eeHistoryKeys.userId": { rule: "cascade", index: "by_user_group_epoch", why: "A person's wrapped history keys go with their account (user plan, generic)." },
  "e2eeKeyPackages.deviceKeyId": { rule: "cascade", index: "by_device", why: "Deleted inline when the device is revoked, and by the device teardown; gcE2eeDevices sweeps any overflow." },
  "messages.mlsGroupId": { rule: "softRef", why: "Groups are deleted only with their room, after its messages; a folded room's group is repointed and retired, and its messages keep decrypting." },
  "mlsCommits.groupId": { rule: "cascade", index: "by_group_epoch", why: "Group teardown (`mlsGroups` step and purgeMlsGroup); gcMlsCommits trims old epochs at 60 days." },
  "mlsCommits.senderDeviceKeyId": { rule: "history", why: "Kept dead on purpose as an audit of who committed; the row is swept at 60 days." },
  "mlsGroups.requestId": { rule: "cascade", index: "by_request", why: "A friend request's group goes with the request (deleteFriendshipRow); an accepted request repoints it to the room first." },
  "mlsGroups.roomId": { rule: "cascade", index: "by_room_status", why: "Room plan `mlsGroups` step pages each group's commits, leaves, welcomes and history keys, then the group.", },
  "mlsLeaves.deviceKeyId": { rule: "setNull", index: "by_device", why: "Claimed by the user plan `e2ee` step, which sets removalPending in the same patch; a device revoke keeps the id (tombstone)." },
  "mlsLeaves.groupId": { rule: "cascade", index: "by_group", why: "Group teardown (`mlsGroups` step and purgeMlsGroup)." },
  "mlsLeaves.userId": { rule: "setNull", index: "by_user", why: "Claimed by the same `e2ee` step: the leaf stays flagged for removal, with no user pointer." },
  "mlsWelcomes.groupId": { rule: "cascade", index: "by_group", why: "Group teardown; gcMlsWelcomes sweeps unconsumed ones at 30 days." },
  "mlsWelcomes.targetDeviceKeyId": { rule: "cascade", index: "by_target", why: "Deleted when consumed, when the device is revoked, and by the device teardown." },
};

/**
 * The storage fields each table owns a `fileRefs` row for: every `file` rule
 * with `fileHold: "ref"`, as `{ table: [field, ...] }`. Derived, so a new strong
 * file field only needs its rule. `files.releaseRowFiles` and `fileBackfill`
 * both walk it. Strong fields are always plain top-level fields.
 */
export const FILE_FIELDS: Record<string, string[]> = (() => {
  const out: Record<string, string[]> = {};
  for (const [key, rule] of Object.entries(REFERENCE_RULES)) {
    if (rule.rule !== "file" || rule.fileHold !== "ref") continue;
    const dot = key.indexOf(".");
    (out[key.slice(0, dot)] ??= []).push(key.slice(dot + 1));
  }
  return out;
})();
