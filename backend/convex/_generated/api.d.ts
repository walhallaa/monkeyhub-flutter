/* eslint-disable */
/**
 * Generated `api` utility.
 *
 * THIS CODE IS AUTOMATICALLY GENERATED.
 *
 * To regenerate, run `npx convex dev`.
 * @module
 */

import type * as accountMerge from "../accountMerge.js";
import type * as accountMergeCore from "../accountMergeCore.js";
import type * as accountMergeLink from "../accountMergeLink.js";
import type * as accountMergeRules from "../accountMergeRules.js";
import type * as accountMergeTypes from "../accountMergeTypes.js";
import type * as adSsv from "../adSsv.js";
import type * as age from "../age.js";
import type * as ageCore from "../ageCore.js";
import type * as alertBurst from "../alertBurst.js";
import type * as appleTokens from "../appleTokens.js";
import type * as auth from "../auth.js";
import type * as badges from "../badges.js";
import type * as bananaCore from "../bananaCore.js";
import type * as bananaRequests from "../bananaRequests.js";
import type * as bookmarks from "../bookmarks.js";
import type * as callFavorites from "../callFavorites.js";
import type * as callHistory from "../callHistory.js";
import type * as callLog from "../callLog.js";
import type * as calls from "../calls.js";
import type * as catalog from "../catalog.js";
import type * as cdnPurge from "../cdnPurge.js";
import type * as challengeCopy from "../challengeCopy.js";
import type * as challenges from "../challenges.js";
import type * as chatFolders from "../chatFolders.js";
import type * as childGuard from "../childGuard.js";
import type * as contentCounts from "../contentCounts.js";
import type * as contentCountsCore from "../contentCountsCore.js";
import type * as contentFilter from "../contentFilter.js";
import type * as continueKeys from "../continueKeys.js";
import type * as crons from "../crons.js";
import type * as dailyNudge from "../dailyNudge.js";
import type * as dayKeys from "../dayKeys.js";
import type * as dbHooks from "../dbHooks.js";
import type * as deletionCore from "../deletionCore.js";
import type * as deletionPlans from "../deletionPlans.js";
import type * as deletionSteps_commentSteps from "../deletionSteps/commentSteps.js";
import type * as deletionSteps_matchSteps from "../deletionSteps/matchSteps.js";
import type * as deletionSteps_messageSteps from "../deletionSteps/messageSteps.js";
import type * as deletionSteps_momentSteps from "../deletionSteps/momentSteps.js";
import type * as deletionSteps_roomSteps from "../deletionSteps/roomSteps.js";
import type * as deletionSteps_userSteps from "../deletionSteps/userSteps.js";
import type * as deletionTestUtils from "../deletionTestUtils.js";
import type * as deletions from "../deletions.js";
import type * as deployment from "../deployment.js";
import type * as designSamples from "../designSamples.js";
import type * as deviceLogin from "../deviceLogin.js";
import type * as e2ee from "../e2ee.js";
import type * as e2eeCore from "../e2eeCore.js";
import type * as e2eeJobs from "../e2eeJobs.js";
import type * as e2eeRead from "../e2eeRead.js";
import type * as e2eeRooms from "../e2eeRooms.js";
import type * as e2eeSend from "../e2eeSend.js";
import type * as e2eeTestUtils from "../e2eeTestUtils.js";
import type * as engagement from "../engagement.js";
import type * as expressions from "../expressions.js";
import type * as family from "../family.js";
import type * as feed from "../feed.js";
import type * as fightSignals from "../fightSignals.js";
import type * as fileBackfill from "../fileBackfill.js";
import type * as fileShare from "../fileShare.js";
import type * as files from "../files.js";
import type * as friends from "../friends.js";
import type * as functions from "../functions.js";
import type * as games from "../games.js";
import type * as games_flow from "../games/flow.js";
import type * as games_futoshiki from "../games/futoshiki.js";
import type * as games_grid from "../games/grid.js";
import type * as games_hints from "../games/hints.js";
import type * as games_minesweeper from "../games/minesweeper.js";
import type * as games_nonogram from "../games/nonogram.js";
import type * as games_patches from "../games/patches.js";
import type * as games_queens from "../games/queens.js";
import type * as games_rng from "../games/rng.js";
import type * as games_starbattle from "../games/starbattle.js";
import type * as games_sudoku from "../games/sudoku.js";
import type * as games_tango from "../games/tango.js";
import type * as games_zip from "../games/zip.js";
import type * as groupCalls from "../groupCalls.js";
import type * as http from "../http.js";
import type * as idToken from "../idToken.js";
import type * as integrity from "../integrity.js";
import type * as integrityE2ee from "../integrityE2ee.js";
import type * as interactionCore from "../interactionCore.js";
import type * as interactions from "../interactions.js";
import type * as lifelines from "../lifelines.js";
import type * as matchCopy from "../matchCopy.js";
import type * as matchCore from "../matchCore.js";
import type * as matches from "../matches.js";
import type * as mentions from "../mentions.js";
import type * as messages from "../messages.js";
import type * as migrations from "../migrations.js";
import type * as moderation from "../moderation.js";
import type * as moderationCore from "../moderationCore.js";
import type * as momentCleanup from "../momentCleanup.js";
import type * as momentComments from "../momentComments.js";
import type * as mute from "../mute.js";
import type * as notifications from "../notifications.js";
import type * as partyGames_fight from "../partyGames/fight.js";
import type * as partyGames_imposter from "../partyGames/imposter.js";
import type * as partyGames_imposterWords from "../partyGames/imposterWords.js";
import type * as partyGames_liarsDice from "../partyGames/liarsDice.js";
import type * as partyGames_race from "../partyGames/race.js";
import type * as partyGames_registry from "../partyGames/registry.js";
import type * as partyGames_types from "../partyGames/types.js";
import type * as passwords from "../passwords.js";
import type * as pins from "../pins.js";
import type * as presence from "../presence.js";
import type * as presenceApi from "../presenceApi.js";
import type * as presenceCore from "../presenceCore.js";
import type * as problemReports from "../problemReports.js";
import type * as profileCopyGate from "../profileCopyGate.js";
import type * as profileMigrations from "../profileMigrations.js";
import type * as profileView from "../profileView.js";
import type * as profiles from "../profiles.js";
import type * as profilesCore from "../profilesCore.js";
import type * as push from "../push.js";
import type * as pushCodec from "../pushCodec.js";
import type * as pushSeal from "../pushSeal.js";
import type * as pushTransport from "../pushTransport.js";
import type * as puzzle from "../puzzle.js";
import type * as ranking from "../ranking.js";
import type * as rateLimit from "../rateLimit.js";
import type * as reactions from "../reactions.js";
import type * as readDismiss from "../readDismiss.js";
import type * as receiptLog from "../receiptLog.js";
import type * as receiptToken from "../receiptToken.js";
import type * as receipts from "../receipts.js";
import type * as recordBook from "../recordBook.js";
import type * as records from "../records.js";
import type * as referenceRules from "../referenceRules.js";
import type * as releases from "../releases.js";
import type * as retention from "../retention.js";
import type * as retiredHandles from "../retiredHandles.js";
import type * as roomAccess from "../roomAccess.js";
import type * as roomAdmin from "../roomAdmin.js";
import type * as roomChangeRequests from "../roomChangeRequests.js";
import type * as roomCleanup from "../roomCleanup.js";
import type * as roomContent from "../roomContent.js";
import type * as roomCounts from "../roomCounts.js";
import type * as roomInvitations from "../roomInvitations.js";
import type * as roomInvites from "../roomInvites.js";
import type * as roomPolicy from "../roomPolicy.js";
import type * as roomState from "../roomState.js";
import type * as roomStateCore from "../roomStateCore.js";
import type * as rooms from "../rooms.js";
import type * as scheduledMessages from "../scheduledMessages.js";
import type * as schemaRefs from "../schemaRefs.js";
import type * as serverDirectory from "../serverDirectory.js";
import type * as sessionCore from "../sessionCore.js";
import type * as sessions from "../sessions.js";
import type * as socialAuth from "../socialAuth.js";
import type * as socialPush from "../socialPush.js";
import type * as speakerColors from "../speakerColors.js";
import type * as store from "../store.js";
import type * as sweep from "../sweep.js";
import type * as systemAccount from "../systemAccount.js";
import type * as systemAvatars from "../systemAvatars.js";
import type * as systemRooms from "../systemRooms.js";
import type * as terms from "../terms.js";
import type * as turnGames_checkers from "../turnGames/checkers.js";
import type * as turnGames_chess from "../turnGames/chess.js";
import type * as turnGames_connectFour from "../turnGames/connectFour.js";
import type * as turnGames_dots from "../turnGames/dots.js";
import type * as turnGames_registry from "../turnGames/registry.js";
import type * as turnGames_reversi from "../turnGames/reversi.js";
import type * as turnGames_ticTacToe from "../turnGames/ticTacToe.js";
import type * as turnGames_types from "../turnGames/types.js";
import type * as typing from "../typing.js";
import type * as unlocks from "../unlocks.js";
import type * as unread from "../unread.js";
import type * as userDerived from "../userDerived.js";
import type * as userDerivedCore from "../userDerivedCore.js";
import type * as userSearch from "../userSearch.js";
import type * as users from "../users.js";
import type * as vanish from "../vanish.js";
import type * as vanishCore from "../vanishCore.js";
import type * as visibility from "../visibility.js";
import type * as visibilityPoint from "../visibilityPoint.js";
import type * as voipPush from "../voipPush.js";
import type * as voipTokens from "../voipTokens.js";
import type * as webPush from "../webPush.js";

import type {
  ApiFromModules,
  FilterApi,
  FunctionReference,
} from "convex/server";

declare const fullApi: ApiFromModules<{
  accountMerge: typeof accountMerge;
  accountMergeCore: typeof accountMergeCore;
  accountMergeLink: typeof accountMergeLink;
  accountMergeRules: typeof accountMergeRules;
  accountMergeTypes: typeof accountMergeTypes;
  adSsv: typeof adSsv;
  age: typeof age;
  ageCore: typeof ageCore;
  alertBurst: typeof alertBurst;
  appleTokens: typeof appleTokens;
  auth: typeof auth;
  badges: typeof badges;
  bananaCore: typeof bananaCore;
  bananaRequests: typeof bananaRequests;
  bookmarks: typeof bookmarks;
  callFavorites: typeof callFavorites;
  callHistory: typeof callHistory;
  callLog: typeof callLog;
  calls: typeof calls;
  catalog: typeof catalog;
  cdnPurge: typeof cdnPurge;
  challengeCopy: typeof challengeCopy;
  challenges: typeof challenges;
  chatFolders: typeof chatFolders;
  childGuard: typeof childGuard;
  contentCounts: typeof contentCounts;
  contentCountsCore: typeof contentCountsCore;
  contentFilter: typeof contentFilter;
  continueKeys: typeof continueKeys;
  crons: typeof crons;
  dailyNudge: typeof dailyNudge;
  dayKeys: typeof dayKeys;
  dbHooks: typeof dbHooks;
  deletionCore: typeof deletionCore;
  deletionPlans: typeof deletionPlans;
  "deletionSteps/commentSteps": typeof deletionSteps_commentSteps;
  "deletionSteps/matchSteps": typeof deletionSteps_matchSteps;
  "deletionSteps/messageSteps": typeof deletionSteps_messageSteps;
  "deletionSteps/momentSteps": typeof deletionSteps_momentSteps;
  "deletionSteps/roomSteps": typeof deletionSteps_roomSteps;
  "deletionSteps/userSteps": typeof deletionSteps_userSteps;
  deletionTestUtils: typeof deletionTestUtils;
  deletions: typeof deletions;
  deployment: typeof deployment;
  designSamples: typeof designSamples;
  deviceLogin: typeof deviceLogin;
  e2ee: typeof e2ee;
  e2eeCore: typeof e2eeCore;
  e2eeJobs: typeof e2eeJobs;
  e2eeRead: typeof e2eeRead;
  e2eeRooms: typeof e2eeRooms;
  e2eeSend: typeof e2eeSend;
  e2eeTestUtils: typeof e2eeTestUtils;
  engagement: typeof engagement;
  expressions: typeof expressions;
  family: typeof family;
  feed: typeof feed;
  fightSignals: typeof fightSignals;
  fileBackfill: typeof fileBackfill;
  fileShare: typeof fileShare;
  files: typeof files;
  friends: typeof friends;
  functions: typeof functions;
  games: typeof games;
  "games/flow": typeof games_flow;
  "games/futoshiki": typeof games_futoshiki;
  "games/grid": typeof games_grid;
  "games/hints": typeof games_hints;
  "games/minesweeper": typeof games_minesweeper;
  "games/nonogram": typeof games_nonogram;
  "games/patches": typeof games_patches;
  "games/queens": typeof games_queens;
  "games/rng": typeof games_rng;
  "games/starbattle": typeof games_starbattle;
  "games/sudoku": typeof games_sudoku;
  "games/tango": typeof games_tango;
  "games/zip": typeof games_zip;
  groupCalls: typeof groupCalls;
  http: typeof http;
  idToken: typeof idToken;
  integrity: typeof integrity;
  integrityE2ee: typeof integrityE2ee;
  interactionCore: typeof interactionCore;
  interactions: typeof interactions;
  lifelines: typeof lifelines;
  matchCopy: typeof matchCopy;
  matchCore: typeof matchCore;
  matches: typeof matches;
  mentions: typeof mentions;
  messages: typeof messages;
  migrations: typeof migrations;
  moderation: typeof moderation;
  moderationCore: typeof moderationCore;
  momentCleanup: typeof momentCleanup;
  momentComments: typeof momentComments;
  mute: typeof mute;
  notifications: typeof notifications;
  "partyGames/fight": typeof partyGames_fight;
  "partyGames/imposter": typeof partyGames_imposter;
  "partyGames/imposterWords": typeof partyGames_imposterWords;
  "partyGames/liarsDice": typeof partyGames_liarsDice;
  "partyGames/race": typeof partyGames_race;
  "partyGames/registry": typeof partyGames_registry;
  "partyGames/types": typeof partyGames_types;
  passwords: typeof passwords;
  pins: typeof pins;
  presence: typeof presence;
  presenceApi: typeof presenceApi;
  presenceCore: typeof presenceCore;
  problemReports: typeof problemReports;
  profileCopyGate: typeof profileCopyGate;
  profileMigrations: typeof profileMigrations;
  profileView: typeof profileView;
  profiles: typeof profiles;
  profilesCore: typeof profilesCore;
  push: typeof push;
  pushCodec: typeof pushCodec;
  pushSeal: typeof pushSeal;
  pushTransport: typeof pushTransport;
  puzzle: typeof puzzle;
  ranking: typeof ranking;
  rateLimit: typeof rateLimit;
  reactions: typeof reactions;
  readDismiss: typeof readDismiss;
  receiptLog: typeof receiptLog;
  receiptToken: typeof receiptToken;
  receipts: typeof receipts;
  recordBook: typeof recordBook;
  records: typeof records;
  referenceRules: typeof referenceRules;
  releases: typeof releases;
  retention: typeof retention;
  retiredHandles: typeof retiredHandles;
  roomAccess: typeof roomAccess;
  roomAdmin: typeof roomAdmin;
  roomChangeRequests: typeof roomChangeRequests;
  roomCleanup: typeof roomCleanup;
  roomContent: typeof roomContent;
  roomCounts: typeof roomCounts;
  roomInvitations: typeof roomInvitations;
  roomInvites: typeof roomInvites;
  roomPolicy: typeof roomPolicy;
  roomState: typeof roomState;
  roomStateCore: typeof roomStateCore;
  rooms: typeof rooms;
  scheduledMessages: typeof scheduledMessages;
  schemaRefs: typeof schemaRefs;
  serverDirectory: typeof serverDirectory;
  sessionCore: typeof sessionCore;
  sessions: typeof sessions;
  socialAuth: typeof socialAuth;
  socialPush: typeof socialPush;
  speakerColors: typeof speakerColors;
  store: typeof store;
  sweep: typeof sweep;
  systemAccount: typeof systemAccount;
  systemAvatars: typeof systemAvatars;
  systemRooms: typeof systemRooms;
  terms: typeof terms;
  "turnGames/checkers": typeof turnGames_checkers;
  "turnGames/chess": typeof turnGames_chess;
  "turnGames/connectFour": typeof turnGames_connectFour;
  "turnGames/dots": typeof turnGames_dots;
  "turnGames/registry": typeof turnGames_registry;
  "turnGames/reversi": typeof turnGames_reversi;
  "turnGames/ticTacToe": typeof turnGames_ticTacToe;
  "turnGames/types": typeof turnGames_types;
  typing: typeof typing;
  unlocks: typeof unlocks;
  unread: typeof unread;
  userDerived: typeof userDerived;
  userDerivedCore: typeof userDerivedCore;
  userSearch: typeof userSearch;
  users: typeof users;
  vanish: typeof vanish;
  vanishCore: typeof vanishCore;
  visibility: typeof visibility;
  visibilityPoint: typeof visibilityPoint;
  voipPush: typeof voipPush;
  voipTokens: typeof voipTokens;
  webPush: typeof webPush;
}>;

/**
 * A utility for referencing Convex functions in your app's public API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = api.myModule.myFunction;
 * ```
 */
export declare const api: FilterApi<
  typeof fullApi,
  FunctionReference<any, "public">
>;

/**
 * A utility for referencing Convex functions in your app's internal API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = internal.myModule.myFunction;
 * ```
 */
export declare const internal: FilterApi<
  typeof fullApi,
  FunctionReference<any, "internal">
>;

export declare const components: {};
