// The only `node:` import in this file, and a type-only one: `buildJevCalls` names the
// handle `openDbReadOnly` hands it. Every other read here is delegated to a sibling module.
import type { DatabaseSync, SQLOutputValue } from 'node:sqlite';
import {
  type Advice,
  type AdviceMovement,
  type AgentTypeUsage,
  type AliasLoadExpectation,
  type AuditSidecar,
  adviceMovement,
  analyzeRequestBody,
  assertJudgeableCorpus,
  attachContextPrompts,
  attributePromptMix,
  type BranchLiveness,
  type BucketBreakdownInput,
  type BucketBreakdownSummary,
  type BucketJudgementRow,
  type BucketJudgementState,
  branchLiveness,
  bucketJudgementState,
  bucketJudgements,
  buildUsageLimits,
  type CliFunctionEntry,
  type CommandPattern,
  type CommandRun,
  type CommandRunProfile,
  type CommandStep,
  type CommandSummary,
  type ComputeDigestOptions,
  type ContextAggregates,
  type ContextDayAggregate,
  type ContextEntry,
  type ContextThreadRow,
  type CostSummary,
  canShipIdea,
  commandRunProfiles,
  computeAliasPosture,
  computeDigest,
  computeSkimDigest,
  contextDayAggregate,
  countBucketJudgementStates,
  countIdeaAreas,
  countIdeaStatuses,
  countSuggestionRecurrences,
  countSuggestionStatuses,
  dayElapsedFraction,
  dayOf,
  deriveRequestErrors,
  deriveSessionNodes,
  diffWirePrompts,
  extractRequestMessage,
  extractRequestTool,
  type FiltersResponse,
  familyLiveness,
  filterRunsByFlags,
  flattenHooks,
  fuzzyAnchoredScoreAll,
  fuzzyMatches,
  fuzzyScoreBest,
  type HookRow,
  heuristicAdvice,
  hookPluginLoadExpectations,
  type IdeaAreaCounts,
  type IdeaClaimRefusal,
  type IdeaClaimRequest,
  type IdeaComment,
  type IdeaEditResult,
  type IdeaEntry,
  type IdeaFiling,
  type IdeaFilter,
  type IdeaMark,
  type IdeaStatus,
  ideaOf,
  ideaRows,
  isAuditSidecar,
  isIdeaArea,
  isPartialDay,
  isThreadId,
  type JobTreeNode,
  jobStateTone,
  type LaunchAlias,
  type LaunchAliasPosture,
  type LinkedSessionError,
  linkRequestErrors,
  type MainHistoryGraph,
  type MixAttribution,
  mainPositions,
  mergeContextDays,
  normalizePlugins,
  type PatternFrequency,
  type PluginRow,
  PROXY_FILTER_INVENTORY,
  type PromptMixDay,
  type PromptRevision,
  type PullRequestRow,
  pairPromptRevisions,
  parseSessionErrors,
  parseSystemPromptExpectedModified,
  parseSystemPromptText,
  patternFrequency,
  promptMatches,
  QUIET_AFTER_MS,
  type RequestBreakdown,
  type RequestErrorSite,
  type RequestMessageDetail,
  type RequestToolDetail,
  type RuleDefect,
  reportDay,
  ruleDefects,
  runKey,
  runTotals,
  SESSION_BUCKET_SIZE,
  type SectionMove,
  type SectionShare,
  type SessionBucket,
  type SessionContextPeak,
  type SessionError,
  type SessionErrorLink,
  type SessionMeta,
  type SessionNode,
  type SessionSuggestion,
  type SkimDigest,
  type SkimKeyTotals,
  type StepReach,
  type StoredConcept,
  type StoredWirePrompt,
  SUGGESTION_DEFECT_THRESHOLDS,
  type SuggestionJudgementWrite,
  type SuggestionRecurrence,
  type SuggestionStatus,
  type SuggestionStatusRow,
  type SuggestionStatusUpdate,
  SYSTEM_PROMPT_MAX_BYTES,
  type SystemPromptDoc,
  sectionShares,
  sessionContextEntries,
  sessionContextPeak,
  sessionDisplayName,
  sessionSuggestionBuckets,
  skimDigestsByDay,
  stepReach,
  suggestFromBreakdown,
  suggestionStatusRows,
  summarizeAgentTypes,
  summarizeBreakdownPatterns,
  summarizeCommands,
  summarizeCost,
  summarizePromptMix,
  summarizeSystemPrompt,
  type TopTool,
  toContextEntry,
  transcriptsOpened,
  type UsageDigest,
  type UsageLimitConfig,
  type UsageLimitsSnapshot,
  type WithheldReport,
  type WriteProvenance,
  wirePromptSectionTexts,
  withheldReport,
  withoutMetaSkills,
} from '@agent-proxy/claude-core';
import { loadArchivedDigest } from './archive.js';
import { type CliBundleInfo, readCliCatalogue, readCliFunctionSource } from './cli-bundle.js';
import { listInstalledCommands } from './command-runs.js';
import { conceptStorePath } from './concepts.js';
import {
  readRemoteConcepts,
  remoteConceptStore,
  remoteConceptStoreLabel,
  searchRemoteConcepts,
} from './concepts-remote.js';
import { type ContextDayKey, cacheContextDay, cachedContextDay } from './context-day-memo.js';
import {
  cacheDayDigest,
  cachedDayDigest,
  clearDayDigestMemo,
  type DayDigestKey,
  memoisedDayDigest,
} from './day-digest-memo.js';
import type { StoredContextDay } from './db/context-day-store.js';
import { openDbReadOnly } from './db/open.js';
import { fileSource, readThreadWindow, readWindow, type SidecarSource, windowDays } from './db/source.js';
import { DEFAULT_PR_LIMIT, resolveRepoDir, servePullRequestBody, servePullRequests } from './github.js';
import {
  claimIdeasInStore,
  commentIdeasInStore,
  fileIdeasInStore,
  markIdeasInStore,
  readIdeasStore,
  resolveIdeasPath,
} from './ideas-store.js';
import {
  deleteJob,
  type JobDeleteResult,
  type JobFileDetail,
  type JobSummary,
  listJobs,
  readJob,
  readJobFile,
} from './jobs.js';
import {
  arrayField,
  type JsonInput,
  type JsonObject,
  jsonField,
  jsonString,
  objectField,
  stringField,
} from './json.js';
import {
  type LoadResult,
  locateRequestBody,
  mergeByTimestamp,
  type ReadOptions,
  type RequestBodyLocation,
  readRequestBody,
  readRetainedSidecar,
  shiftDay,
  today,
} from './logs.js';
import {
  type LocalDivergence,
  readLocalDivergence,
  readMainHistory,
  setLineHidden,
  slideMain,
  syncLocal,
} from './main-history.js';
import { type PrSessionIndex, readPrSessions } from './pr-sessions.js';
import {
  listProjectMemories,
  listProjects,
  type MemoryDetail,
  type MemoryFileSummary,
  type ProjectSummary,
  readMemory,
} from './projects.js';
import { classifierPromptHashes, readStoredPrompt, readStoredPrompts } from './prompt-store.js';
import { resolveRetentionDays } from './retention.js';
import {
  type SessionDetail,
  type SessionGraph,
  type SessionNodeTexts,
  type SessionSummary,
  threadIdForBody,
} from './sessions.js';
import { readDeviceSettings, resolveSettingsPath } from './settings.js';
import { readLaunchAliases } from './shell-rc.js';
import {
  judgeSuggestionStatusStore,
  readSuggestionStatusStore,
  resolveSuggestionStatusPath,
  updateSuggestionStatusStore,
} from './suggestion-status.js';
import { readSystemPromptFile, resolveSystemPromptPath, writeSystemPromptFile } from './system-prompt.js';
import { loadArchivedUsage, loadLearnedCeilings } from './usage-history.js';
import { loadLiveUsage } from './usage-live.js';

export interface SummaryResponse {
  digest: UsageDigest;
  advice: Advice[];
  /**
   * One entry per piece of advice, saying whether the metric it fired on has
   * moved since the last day that recorded anything. The dashboard collapses the
   * steady ones rather than dropping them — see `adviceMovement`.
   */
  movement: AdviceMovement[];
  meta: { date: string; files: number; parseErrors: number };
}

/**
 * One reporting day's sidecars, archived half first so the stream stays
 * chronological — a one-day {@link readWindow}, kept as a name because a day is
 * what the summary, tools and skim routes are actually asking for.
 */
async function daySidecars(
  logDir: string,
  date: string,
  now: Date,
  source: SidecarSource,
  archiveDir?: string,
  opts: Omit<ReadOptions, 'date' | 'sinceDays'> = {},
): Promise<LoadResult> {
  // Two calls rather than one conditional spread: a caller that named no
  // archive wants the key absent, not present and `undefined`.
  if (archiveDir === undefined) return readWindow(logDir, { ...opts, date }, now, source);
  return readWindow(logDir, { ...opts, date, archiveDir }, now, source);
}

/**
 * How far back the summary will look for a day to compare against. Reached only
 * when every day in between was idle; a longer gap leaves the trend unreported.
 */
const SUMMARY_BASELINE_LOOKBACK_DAYS = 14;

/**
 * The days before `day` that the trend is measured against, oldest→newest. The
 * walk stops at the first day that captured anything; the idle days it passed are
 * returned too, since whether one is empty is decided per field.
 *
 * A walked day with no raw sidecars falls back to its finalized digest, the same
 * order {@link buildTrends} resolves an archived day in. Raw triples are pruned
 * on a retention clock while a finalized digest is kept indefinitely.
 */
async function baselineDigests(
  logDir: string,
  day: string,
  now: Date,
  source: SidecarSource,
  classifierHashes: ReadonlySet<string>,
  archiveDir?: string,
): Promise<UsageDigest[]> {
  // Sequential, unlike {@link buildTrends}'s: the walk stops at the first day
  // that captured anything, and a day resolving to nothing is never memoised, so
  // loading the run together would re-read the same idle days on every request.
  const digests: UsageDigest[] = [];
  for (let back = 1; back <= SUMMARY_BASELINE_LOOKBACK_DAYS; back += 1) {
    const digest = await baselineDayDigest(logDir, shiftDay(day, -back), now, source, classifierHashes, archiveDir);
    digests.unshift(digest);
    if (digest.requestCount > 0) break;
  }
  return digests;
}

/**
 * One baseline day's digest, memoised once the day can no longer change.
 *
 * The memo is consulted before either half is read, so a hit costs no corpus read
 * — including on a cold process, which reads the day's row instead. The result is
 * kept only when the live directory contributed nothing — a day it still holds
 * part of is mid-rotation, and is recomputed on every read.
 */
async function baselineDayDigest(
  logDir: string,
  date: string,
  now: Date,
  source: SidecarSource,
  classifierHashes: ReadonlySet<string>,
  archiveDir?: string,
): Promise<UsageDigest> {
  const key: DayDigestKey = { logDir, date, source, classifierHashes };
  // Assigned only when the caller named an archive, so a key built without one
  // keeps the shape it has always had: `archiveDir` optional and absent.
  if (archiveDir !== undefined) key.archiveDir = archiveDir;
  const hit = cachedDayDigest(key);
  if (hit) return hit;

  const [archived, live] = await Promise.all([
    source.readArchivedDay(logDir, date, { archiveDir }),
    source.readSidecars(logDir, { date }, now),
  ]);

  // Nothing on record either side: the finalized digest outlives the raw triples.
  if (archived.files === 0 && live.files === 0) {
    const finalized = archiveDir ? await loadArchivedDigest(archiveDir, date) : null;
    // An absent day is left uncached — its archive may simply not have run yet.
    return finalized ? cacheDayDigest(key, now, finalized, true) : computeDigest([], { date, classifierHashes });
  }

  // Archived half first, so the stream stays chronological across the seam.
  const digest = computeDigest([...archived.sidecars, ...live.sidecars], { date, classifierHashes });
  return cacheDayDigest(key, now, digest, live.files === 0);
}

/**
 * One day's digest + advice, with each field's trend computed against the last
 * earlier day that recorded it. Every day read spans the archive and the live
 * dir — see {@link daySidecars}.
 *
 * `source` selects where the sidecars come from: the directory scan by default,
 * the SQLite substrate when the parity harness or shadow mode asks for it. See
 * `server/src/db/source.ts`.
 */
export async function buildSummary(
  logDir: string,
  date?: string,
  now: Date = new Date(),
  archiveDir?: string,
  source: SidecarSource = fileSource,
): Promise<SummaryResponse> {
  const day = date ?? today(now);
  const [cur, classifierHashes] = await Promise.all([
    daySidecars(logDir, day, now, source, archiveDir),
    classifierPromptHashes(logDir),
  ]);
  const priorDigests = await baselineDigests(logDir, day, now, source, classifierHashes, archiveDir);
  const digest = computeDigest(cur.sidecars, { date: day, priorDigests, classifierHashes });
  const advice = heuristicAdvice.advise(digest);
  // `baselineDigests` walks backwards and unshifts, so the busy day it stopped on is
  // first; the idle days it passed carry no metric worth comparing against.
  const prior = priorDigests.find((d) => d.requestCount > 0) ?? null;
  return {
    digest,
    advice,
    movement: adviceMovement(advice, digest, prior),
    meta: { date: day, files: cur.files, parseErrors: cur.parseErrors },
  };
}

export interface UsageResponse {
  usage: UsageLimitsSnapshot;
  meta: { files: number; parseErrors: number };
}

/**
 * One sidecar per source file, first occurrence winning.
 *
 * Archiving is expected to *move* files, so live and archived reads should not
 * overlap — but a copy-based archiver would double every request in the seam.
 * Entries without a `__file` are passed through rather than collapsed together.
 */
function dedupeByFile(sidecars: readonly unknown[]): unknown[] {
  const seen = new Set<string>();
  const out: unknown[] = [];
  for (const s of sidecars) {
    // SAFETY: every member of a sidecar stream is a JSON document — the file
    // reader pushes `JSON.parse` output from an `.audit.json`, the substrate
    // pushes the object it assembles out of columns — so it is inside
    // `JsonValue`. `stringField` answers `undefined` for a member carrying no
    // string `__file`, which is the case the loop already passes through.
    const file = stringField(s as JsonInput, '__file');
    if (file === undefined) {
      out.push(s);
      continue;
    }
    if (seen.has(file)) continue;
    seen.add(file);
    out.push(s);
  }
  return out;
}

/**
 * The live usage meters, over the trailing week — the widest window any meter
 * spans. `sinceDays: 8` rather than 7 because the filter is day-granular while the
 * windows are instant-granular; the extra day covers the partial day.
 *
 * The live directory holds roughly a day, so on its own it leaves a weekly window
 * counting a few hours and calling it a week. Archived days are read alongside it,
 * and the retained days passed through so `coverage` can see a hole in the window.
 * Ceilings come from a wider slice again, precomputed and cached — see
 * `usage-history.ts`.
 */
export async function buildUsage(
  logDir: string,
  limits: UsageLimitConfig,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<UsageResponse> {
  // Four independent loads, issued together rather than awaited in sequence —
  // none takes an input from another. The archived read and the ceilings read
  // overlap by eight days; `usage-history.ts` keys reads in flight, so a shared
  // day is still read once.
  const [live, archived, learned, liveUsage] = await Promise.all([
    source.readSidecars(logDir, { sinceDays: 8, includeFile: true }, now),
    loadArchivedUsage(logDir, now, source),
    loadLearnedCeilings(logDir, now, source),
    loadLiveUsage(logDir, now),
  ]);

  const sidecars = dedupeByFile([...live.sidecars, ...archived.sidecars]);
  // The live directory is the current day's destination, so that day is retained
  // whether or not anything landed in it; days a live sidecar names are retained
  // too, for a deployment that rotates less eagerly than the default.
  const retainedDays = new Set<string>([today(now), ...archived.retainedDays]);
  for (const s of live.sidecars) {
    // SAFETY: the live half of the same sidecar stream `dedupeByFile` reads, so
    // a member is a parsed audit document; a sidecar with no string `timestamp`
    // names no day and is skipped, as it was before.
    const ts = stringField(s as JsonInput, 'timestamp');
    const day = ts === undefined ? null : reportDay(ts);
    if (day) retainedDays.add(day);
  }

  return {
    usage: buildUsageLimits(sidecars, {
      limits,
      learned,
      retainedDays: [...retainedDays],
      live: liveUsage.live,
      anchors: liveUsage.anchors,
      fiveHourAbsentAt: liveUsage.fiveHourAbsentAt,
      now,
    }),
    meta: { files: sidecars.length, parseErrors: live.parseErrors + archived.parseErrors },
  };
}

/**
 * Which reporting days a rebuild has to recompute.
 *
 * A set names every reporting day one debounce tick's fs events touched; one
 * tick can coalesce writes across several days, hence a set. `null` means the
 * change could not be placed on any day, and rebuilds the whole payload — every
 * uncertainty resolves to `null`.
 */
export type RebuildScope = ReadonlySet<string> | null;

/** `<utc-timestamp>_anthropic.{audit.json,md,request.txt}` — the proxy's per-request triple. */
const SIDECAR_FILE_RE = /^(\d{4}-\d{2}-\d{2})T[^/\\]*_anthropic\.(?:audit\.json|md|request\.txt)$/;

/**
 * The reporting days one changed file in the live log directory could carry
 * requests for, or `null` when it carries none that can be named.
 *
 * File names carry the proxy's **UTC** timestamp while a reporting day is a
 * `REPORT_TZ` day, and `REPORT_TZ` is behind UTC — so a file named `D…` holds a
 * request from `D` or from `D-1`. That is the exact inverse of the superset
 * `readSidecars` matches for a day (`startsWith(date) || startsWith(date + 1)`),
 * and the two have to stay inverses or a scoped rebuild would miss a capture.
 *
 * Every other name under the log directory — a nested write, a status file, an
 * editor temp file, an unnamed event — is out of band and answers `null`.
 */
export function sidecarDays(file: string | null | undefined): ReadonlySet<string> | null {
  const utcDay = file ? SIDECAR_FILE_RE.exec(file)?.[1] : undefined;
  if (!utcDay) return null;
  return new Set([shiftDay(utcDay, -1), utcDay]);
}

/**
 * One debounce tick's scope: the union of the days its files touched, or `null`
 * as soon as any one of them is out of band — including a tick that reported no
 * file name at all, which is what `fs.watch` gives on the platforms that cannot
 * name the entry that changed.
 */
export function rebuildScope(files: Iterable<string | null | undefined>): RebuildScope {
  const days = new Set<string>();
  let seen = false;
  for (const file of files) {
    seen = true;
    const touched = sidecarDays(file);
    if (!touched) return null;
    for (const day of touched) days.add(day);
  }
  return seen ? days : null;
}

/** Whether a payload that reads `covers` can have moved under `scope`. */
export function rebuildNeeded(scope: RebuildScope, covers: Iterable<string>): boolean {
  if (scope === null) return true;
  for (const day of covers) if (scope.has(day)) return true;
  return false;
}

/** The inclusive run of `length` reporting days ending at `end`. */
function daysEndingAt(end: string, length: number): Set<string> {
  const days = new Set<string>();
  for (let back = 0; back < length; back += 1) days.add(shiftDay(end, -back));
  return days;
}

/**
 * The reporting days {@link buildSummary} reads: the day it reports, plus the
 * baseline walk behind it. An unpinned summary always carries today, which is
 * what keeps the day in progress recomputing on every capture.
 */
export function summaryDays(date: string | undefined, now: Date): ReadonlySet<string> {
  return daysEndingAt(date ?? today(now), SUMMARY_BASELINE_LOOKBACK_DAYS + 1);
}

/**
 * The widest window {@link buildUsage} spans — the learned ceilings' 28 days in
 * `usage-history.ts`, longer than either the meters' trailing week or the
 * archived read's eight days. Over-covering is the safe direction: a spare day
 * costs one needless rebuild, a missing one silently drops a capture.
 */
const USAGE_WINDOW_DAYS = 28;

/** The reporting days {@link buildUsage} reads — see {@link USAGE_WINDOW_DAYS}. */
export function usageDays(now: Date): ReadonlySet<string> {
  return daysEndingAt(today(now), USAGE_WINDOW_DAYS);
}

/**
 * {@link buildSummary} under a rebuild scope: the same response, or `null` for
 * "nothing to send" when this tick's days are days the summary never reads.
 *
 * The narrowing is the **skip**, not a partial payload: a scope that does touch
 * the summary's days rebuilds in full, which `day-digest-memo.ts` keeps cheap.
 */
export async function buildSummaryScoped(
  scope: RebuildScope,
  logDir: string,
  date: string | undefined,
  now: Date,
  archiveDir?: string,
  source: SidecarSource = fileSource,
): Promise<SummaryResponse | null> {
  if (!rebuildNeeded(scope, summaryDays(date, now))) return null;
  return buildSummary(logDir, date, now, archiveDir, source);
}

/** {@link buildUsage} under a rebuild scope — the same skip, over {@link usageDays}. */
export async function buildUsageScoped(
  scope: RebuildScope,
  logDir: string,
  limits: UsageLimitConfig,
  now: Date,
  source: SidecarSource = fileSource,
): Promise<UsageResponse | null> {
  if (!rebuildNeeded(scope, usageDays(now))) return null;
  return buildUsage(logDir, limits, now, source);
}

export interface TrendsResponse {
  digests: UsageDigest[];
  meta: {
    days: number;
    files: number;
    parseErrors: number;
    archivedDays: number;
    /**
     * Days a model filter had to leave out: on record only as a finalized daily
     * digest, which counts requests per model but not the tokens or spend behind
     * them, so it cannot be split. Always zero without a filter.
     */
    unfilterableDays: number;
  };
}

/**
 * Test-only: drop the closed-day digest cache — the in-process memo and the rows
 * behind it both.
 *
 * Kept under its original name because `parity.ts` and the split-day tests call
 * it; the store itself lives in `day-digest-memo.ts`.
 */
export function clearRawArchiveCache(): void {
  clearDayDigestMemo();
}

/**
 * One archived day's digest, computed from the raw sidecars the summary job
 * moved into `<logDir>/archive/<date>/`. `null` when that day isn't archived.
 *
 * Read through the memo, so a closed day is computed once and then kept — in this
 * process, and in a row every later process reads instead of recomputing. Today is
 * excluded by the memo itself — the archiver rotates on the UTC day while a
 * reporting day is a `REPORT_TZ` day, so the archive can already hold part of
 * the day in progress.
 */
async function rawArchivedDigest(
  logDir: string,
  date: string,
  now: Date,
  source: SidecarSource,
  classifierHashes: ReadonlySet<string>,
  archiveDir?: string,
): Promise<UsageDigest | null> {
  const key: DayDigestKey = { logDir, date, source, classifierHashes };
  // Assigned only when the caller named an archive, so a key built without one
  // keeps the shape it has always had: `archiveDir` optional and absent.
  if (archiveDir !== undefined) key.archiveDir = archiveDir;
  return memoisedDayDigest(key, now, async () => {
    const { sidecars, files } = await source.readArchivedDay(logDir, date, { archiveDir });
    if (files === 0) return null;
    return computeDigest(sidecars, { date, classifierHashes });
  });
}

/**
 * One finished day's digest: the raw archived triples where they survive,
 * otherwise the finalized `digest.json` the summary job wrote. `null` when the
 * day is on record in neither.
 *
 * Raw triples are pruned on a retention clock while a finalized digest is kept
 * indefinitely, so the raw read comes first and the finalized one is the tail.
 */
async function archivedDayDigest(
  logDir: string,
  date: string,
  now: Date,
  source: SidecarSource,
  classifierHashes: ReadonlySet<string>,
  archiveDir?: string,
): Promise<UsageDigest | null> {
  const raw = await rawArchivedDigest(logDir, date, now, source, classifierHashes, archiveDir);
  if (raw) return raw;
  return archiveDir ? await loadArchivedDigest(archiveDir, date) : null;
}

/** How {@link buildTrends} resolved one day before any digest was computed. */
type DayRead =
  | { date: string; kind: 'finalized'; digest: UsageDigest | null }
  | { date: string; kind: 'raw'; sidecars: unknown[]; archived: boolean }
  // Only reachable under a model filter: the day survives as a finalized digest
  // alone, which no filter can split, so it is dropped and counted instead.
  | { date: string; kind: 'unfilterable'; onRecord: boolean };

/** Live sidecars bucketed by the reporting day they fall in, malformed ones dropped. */
function liveSidecarsByDay(sidecars: readonly unknown[]): Map<string, unknown[]> {
  const byDate = new Map<string, unknown[]>();
  for (const s of sidecars) {
    if (!isAuditSidecar(s)) continue;
    const day = dayOf(s);
    const bucket = byDate.get(day) ?? [];
    bucket.push(s);
    byDate.set(day, bucket);
  }
  return byDate;
}

/**
 * Per-day digests for the last `days` days, oldest→newest.
 *
 * A reporting day is a `REPORT_TZ` day, but the summary job rotates `logs/`
 * into `archive/<date>/` on the *UTC* day. The boundaries do not line up, so a
 * day near the present is split — earlier hours archived, later ones still
 * live — and is read from both halves and digested as one.
 *
 * A day with no live requests at all is fully archived, so its digest is read
 * (and cached) whole, falling back to the archive of finalized digests.
 *
 * `models` narrows every day to the requests made against those models. It is
 * applied to the raw sidecars, the only record carrying a model per request, so a
 * day left with nothing but its finalized digest is dropped and counted in
 * `meta.unfilterableDays`. A day that captured traffic but none of it against these
 * models stays in the window as a zero.
 */
export async function buildTrends(
  logDir: string,
  days: number,
  now: Date = new Date(),
  archiveDir?: string,
  source: SidecarSource = fileSource,
  models?: readonly string[],
): Promise<TrendsResponse> {
  // An empty list is no filter, so the fast path below stays the unfiltered one.
  const wanted = models?.length ? new Set(models) : undefined;
  const { sidecars, files, parseErrors } = await source.readSidecars(logDir, { sinceDays: days }, now);
  const classifierHashes = await classifierPromptHashes(logDir);
  const liveByDate = liveSidecarsByDay(sidecars);

  const end = today(now);
  const dates: string[] = [];
  for (let i = days - 1; i >= 0; i -= 1) dates.push(shiftDay(end, -i));

  // Resolved first, digested second: `trend` chains each day against the one before it.
  // Every day goes out together: the days are independent, and a closed one with
  // nothing live left comes straight back from the memo after its first read.
  const reads = await Promise.all(
    dates.map(async (date): Promise<DayRead> => {
      const live = liveByDate.get(date);
      if (!live?.length) {
        // The memo below holds whole-day digests, so a filter cannot go through it.
        if (wanted) {
          const archived = await source.readArchivedDay(logDir, date, { archiveDir });
          if (archived.files > 0) return { date, kind: 'raw', sidecars: archived.sidecars, archived: true };
          const finalized = archiveDir ? await loadArchivedDigest(archiveDir, date) : null;
          return { date, kind: 'unfilterable', onRecord: !!finalized };
        }
        return {
          date,
          kind: 'finalized',
          digest: await archivedDayDigest(logDir, date, now, source, classifierHashes, archiveDir),
        };
      }
      // The archived slice precedes the live one, so this order stays chronological.
      const archived = await source.readArchivedDay(logDir, date, { archiveDir });
      return { date, kind: 'raw', sidecars: [...archived.sidecars, ...live], archived: archived.files > 0 };
    }),
  );

  const raw = new Map<string, unknown[]>();
  const finalized = new Map<string, UsageDigest>();
  let archivedDays = 0;
  let unfilterableDays = 0;
  for (const read of reads) {
    if (read.kind === 'unfilterable') {
      if (read.onRecord) unfilterableDays += 1;
      continue;
    }
    if (read.kind === 'finalized') {
      if (!read.digest) continue;
      finalized.set(read.date, read.digest);
      archivedDays += 1;
      continue;
    }
    if (read.archived) archivedDays += 1;
    raw.set(read.date, read.sidecars);
  }

  const digests: UsageDigest[] = [];
  for (const date of dates) {
    const bucket = raw.get(date);
    const opts: ComputeDigestOptions = { date, priorDigests: digests, classifierHashes };
    // `models` stays absent when nothing was asked for: `computeDigest` reads an
    // empty or missing set as "every model", and an explicit `undefined` would
    // have to mean the same thing by accident rather than by contract.
    if (wanted) opts.models = wanted;
    const digest: UsageDigest | undefined = bucket ? computeDigest(bucket, opts) : finalized.get(date);
    if (!digest) continue;
    digests.push(digest);
  }
  return { digests, meta: { days, files, parseErrors, archivedDays, unfilterableDays } };
}

/** A prompt revision with both outlines resolved and diffed. */
export interface PromptRevisionDetail extends PromptRevision {
  /** null when the store has no record for that hash — a prompt the proxy never saw. */
  prior: StoredWirePrompt | null;
  current: StoredWirePrompt | null;
  /** Biggest absolute move first; empty when either outline is missing. */
  moves: SectionMove[];
}

export interface PromptMixResponse {
  /** Oldest first, one per day with captured traffic. */
  days: PromptMixDay[];
  /** The two most recent days, decomposed. null when only one day has traffic. */
  attribution: MixAttribution | null;
  /** Section-level detail for prompts that changed across that pair. */
  revisions: PromptRevisionDetail[];
  /** Set when the newest day is still in progress, so its mean is a part-day figure. */
  partial: { date: string; elapsed: number } | null;
  meta: { days: number; files: number; parseErrors: number; archivedDays: number; outlinesFound: number };
}

/** One day of prompt cohorts, oldest first, plus what it cost to read them. */
interface PromptMixWindow {
  mix: PromptMixDay[];
  files: number;
  parseErrors: number;
  archivedDays: number;
}

/**
 * The window both prompt routes decompose. The live dir holds a day or two; the
 * rest of the window is archived sidecars, summarized the same way.
 *
 * Day boundaries split across the two the same way {@link buildTrends} describes,
 * so a day holding live requests is still summarized over both halves.
 */
async function promptMixWindow(
  logDir: string,
  days: number,
  now: Date,
  source: SidecarSource,
): Promise<PromptMixWindow> {
  const { byDay, files, parseErrors, archivedDays } = await readWindow(logDir, { sinceDays: days }, now, source);
  const mix = [...byDay.entries()]
    .filter(([, bucket]) => bucket.length > 0)
    .map(([date, bucket]) => summarizePromptMix(bucket, date))
    .sort((a, b) => a.date.localeCompare(b.date));

  return { mix, files, parseErrors, archivedDays };
}

/**
 * Why `avgSystemPromptBytes` sits where it does: the day's cohorts, the move
 * since the day before split into traffic mix and prompt size, and the sections
 * that changed when a prompt was rewritten.
 */
export async function buildPromptMix(
  logDir: string,
  days: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<PromptMixResponse> {
  const { mix, files, parseErrors, archivedDays } = await promptMixWindow(logDir, days, now, source);
  const current = mix.at(-1);
  const prior = mix.at(-2);
  const attribution = current && prior ? attributePromptMix(prior, current) : null;

  const revisions: PromptRevisionDetail[] = [];
  let outlinesFound = 0;
  if (current && prior) {
    const paired = pairPromptRevisions(prior, current);
    const outlines = await readStoredPrompts(
      logDir,
      paired.flatMap((r) => [r.priorHash, r.hash]),
    );
    outlinesFound = outlines.size;
    for (const revision of paired) {
      const before = outlines.get(revision.priorHash) ?? null;
      const after = outlines.get(revision.hash) ?? null;
      revisions.push({
        ...revision,
        prior: before,
        current: after,
        moves: before && after ? diffWirePrompts(before, after) : [],
      });
    }
  }

  return {
    days: mix,
    attribution,
    revisions,
    partial:
      current && isPartialDay(current.date, now)
        ? { date: current.date, elapsed: dayElapsedFraction(current.date, now) }
        : null,
    meta: { days, files, parseErrors, archivedDays, outlinesFound },
  };
}

/** One day this prompt ran, and what it did to that day's mean. */
export interface PromptDayUsage {
  date: string;
  requests: number;
  /** Fraction of that day's requests, 0–1. */
  share: number;
  meanBytes: number;
  /** `share × meanBytes` — this prompt's bytes of the day's mean. */
  contribution: number;
  /** The whole day's mean, so the contribution reads as a fraction of it. */
  dayMeanBytes: number;
}

export interface PromptDetailResponse {
  hash: string;
  /** The cohort's own label; the short hash alone when no request sent it. */
  label: string;
  /** Models that sent it, most requests first. */
  models: string[];
  /** null when the store has no outline — the prompt ran before capture existed. */
  outline: StoredWirePrompt | null;
  /** Largest share first; empty without an outline. */
  sections: SectionShare[];
  /** Oldest first, one entry per day of the window that sent this prompt. */
  usage: PromptDayUsage[];
  meta: { days: number; files: number; parseErrors: number; archivedDays: number };
}

/**
 * One prompt from the cohort table, opened up: the sections it is made of and
 * the days it ran.
 *
 * A legacy cohort is keyed by model and size band rather than by a prompt, so
 * it has no outline; it comes back with an empty `usage` and a null `outline`
 * rather than an error, as does an unseen hash.
 */
export async function buildPromptDetail(
  logDir: string,
  hash: string,
  days: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<PromptDetailResponse> {
  const { mix, files, parseErrors, archivedDays } = await promptMixWindow(logDir, days, now, source);

  const usage: PromptDayUsage[] = [];
  const models = new Map<string, number>();
  let label = hash.slice(0, 8);
  for (const day of mix) {
    const cohort = day.cohorts.find((c) => c.key === hash);
    if (!cohort) continue;
    label = cohort.label;
    for (const model of cohort.models) models.set(model, (models.get(model) ?? 0) + cohort.requests);
    usage.push({
      date: day.date,
      requests: cohort.requests,
      share: cohort.share,
      meanBytes: cohort.meanBytes,
      contribution: cohort.contribution,
      dayMeanBytes: day.meanBytes,
    });
  }

  const outline = await readStoredPrompt(logDir, hash);
  return {
    hash,
    label,
    models: [...models.entries()].sort((a, b) => b[1] - a[1]).map(([m]) => m),
    outline,
    sections: outline ? sectionShares(outline) : [],
    usage,
    meta: { days, files, parseErrors, archivedDays },
  };
}

/** One block's worth of a heading's text, since a heading can repeat across blocks. */
export interface PromptSectionPart {
  block: number;
  bytes: number;
  text: string;
}

export interface PromptSectionResponse {
  hash: string;
  /** The heading as the "what it is made of" table names it. */
  heading: string;
  level: number;
  /** Bytes and share summed across blocks, matching that table's row. */
  bytes: number;
  share: number;
  /** Blocks the heading appears in, ascending. */
  blocks: number[];
  /** Text per block, block order. Empty when no captured body still carries it. */
  parts: PromptSectionPart[];
  /** The request the text was read back from; null when none survives. */
  file: string | null;
  meta: { days: number; files: number; parseErrors: number; candidates: number };
}

/** Bodies to open before giving up on recovering a prompt's text. */
const SECTION_BODY_TRIES = 8;

/**
 * The `__file` handles of requests that sent this prompt, newest first. Reads
 * the live directory and the window's archived days, since the live one holds
 * roughly today and a prompt's cohort spans the window.
 */
async function filesForPromptHash(
  logDir: string,
  hash: string,
  days: number,
  now: Date,
  source: SidecarSource,
): Promise<{ files: string[]; read: number; parseErrors: number }> {
  const found = new Set<string>();
  let read = 0;
  let parseErrors = 0;

  const collect = (sidecars: readonly unknown[]) => {
    for (const s of sidecars) {
      // SAFETY: a sidecar stream member is a JSON document — parsed from an
      // `.audit.json` on the file side, assembled from columns on the DB side —
      // so it is inside `JsonValue`, and each reader below answers `undefined`
      // for a document missing the step it asks for.
      const document = s as JsonInput;
      const file = stringField(document, '__file');
      if (file && stringField(objectField(jsonField(document, 'request'), 'system'), 'hash') === hash) {
        found.add(file);
      }
    }
  };

  const window = await readWindow(logDir, { sinceDays: days, includeFile: true }, now, source);
  read += window.files;
  parseErrors += window.parseErrors;
  collect(window.sidecars);

  // Names lead with their timestamp, so this is newest-first — the likeliest to
  // still have a body behind it.
  return { files: [...found].sort().reverse(), read, parseErrors };
}

/**
 * One row of "what it is made of", opened up to the text behind it.
 *
 * The stored outline keeps byte counts only, so the text has to come back from a
 * request body that sent this prompt — any of them, since the hash is over the
 * prompt itself. Bodies age out well before outlines do, so `parts` comes back
 * empty rather than erroring once every candidate has been evicted.
 *
 * `index` addresses the ranked section table, not the raw outline. Throws a
 * labelled error the server maps to 404 for an unknown hash or index.
 */
export async function buildPromptSection(
  logDir: string,
  hash: string,
  index: number,
  days: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<PromptSectionResponse> {
  const outline = await readStoredPrompt(logDir, hash);
  if (!outline) throw new Error(`prompt outline not found: ${hash}`);

  const row = sectionShares(outline)[index];
  if (!row) throw new Error(`prompt section index out of range: ${index}`);

  const { files: candidates, read, parseErrors } = await filesForPromptHash(logDir, hash, days, now, source);

  // Spans of the outline carrying this heading, in outline order — the same
  // order `wirePromptSectionTexts` answers in.
  const spans = outline.sections.flatMap((s, i) =>
    s.heading === row.heading ? [{ at: i, block: s.block, bytes: s.bytes }] : [],
  );

  let parts: PromptSectionPart[] = [];
  let file: string | null = null;
  for (const candidate of candidates.slice(0, SECTION_BODY_TRIES)) {
    let texts: string[];
    try {
      const { body } = await readRequestBody(logDir, candidate);
      // SAFETY: `readRequestBody` hands back what `JSON.parse` made of the
      // captured request text, so the body is inside `JsonValue`; a body with no
      // `system` reads as `undefined`, and the outline check below rejects it.
      texts = wirePromptSectionTexts(jsonField(body as JsonInput, 'system'));
    } catch {
      continue; // evicted, unreadable, or not the shape we expect
    }
    // A body whose outline no longer lines up is not the prompt this hash names.
    if (texts.length !== outline.sections.length) continue;
    parts = spans.map((s) => ({ block: s.block, bytes: s.bytes, text: texts[s.at]! }));
    file = candidate;
    break;
  }

  return {
    hash,
    heading: row.heading,
    level: row.level,
    bytes: row.bytes,
    share: row.share,
    blocks: row.blocks,
    parts,
    file,
    meta: { days, files: read, parseErrors, candidates: candidates.length },
  };
}

export interface ToolsResponse {
  date: string;
  topTools: TopTool[];
  meta: { files: number; parseErrors: number };
}

/** The full ranked tool-bloat table for a day. */
export async function buildTools(
  logDir: string,
  date?: string,
  now: Date = new Date(),
  archiveDir?: string,
  source: SidecarSource = fileSource,
): Promise<ToolsResponse> {
  const day = date ?? today(now);
  const { sidecars, files, parseErrors } = await daySidecars(logDir, day, now, source, archiveDir);
  const digest = computeDigest(sidecars, { date: day, topN: 200 });
  return { date: day, topTools: digest.topTools, meta: { files, parseErrors } };
}

export interface ToolSchemaResponse {
  name: string;
  /**
   * The tool definition as it went over the wire, pretty-printed. Null once
   * every captured body carrying it has aged out — the sidecar keeps the tool's
   * size forever, but only a body holds its text.
   */
  schema: string | null;
  /** Wire bytes of this one definition, from the newest sidecar that carried it. */
  bytes: number;
  estTokens: number;
  /** Requests in the window that shipped this tool. */
  requests: number;
  /** This tool's share of every tool byte in the window, 0–1. */
  shareOfToolBytes: number;
  /** The request the schema was read back from; null when none survives. */
  file: string | null;
  meta: { days: number; files: number; parseErrors: number; candidates: number };
}

/** Bodies to open before giving up on recovering a tool's schema. */
const SCHEMA_BODY_TRIES = 8;

/**
 * One line item of the fixed prefix, opened up to the JSON behind it — the text
 * a tool's size is made of, where the tool table shows only the size.
 *
 * Like a prompt section, the schema has to come back from a captured body, so it
 * comes back null rather than erroring once the bodies have been evicted.
 */
export async function buildToolSchema(
  logDir: string,
  name: string,
  days: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<ToolSchemaResponse> {
  const { sidecars, files, parseErrors } = await readWindow(
    logDir,
    { sinceDays: days, includeFile: true },
    now,
    source,
  );

  const candidates = new Set<string>();
  let requests = 0;
  let bytes = 0;
  let estTokens = 0;
  let toolBytesTotal = 0;
  let namedBytesTotal = 0;

  for (const s of sidecars) {
    if (!isAuditSidecar(s)) continue;
    for (const t of s.tools) toolBytesTotal += t.bytes;
    const hit = s.tools.find((t) => t.name === name);
    if (!hit) continue;
    requests += 1;
    namedBytesTotal += hit.bytes;
    // Sidecars arrive newest-last, so the last writer wins — the current size.
    bytes = hit.bytes;
    estTokens = hit.estTokens;
    // SAFETY: an `includeFile: true` read hangs the sidecar's own file name off
    // the document as `__file`, a key `AuditSidecar` does not declare, so the
    // intersection adds exactly that one and nothing else is claimed about `s`.
    // A sidecar read without the handle names no body to open and adds no
    // candidate, which is what the tag check decided.
    const file = (s as AuditSidecar & { __file?: string }).__file;
    if (file !== undefined) candidates.add(file);
  }

  // Newest first: names lead with their timestamp, and a recent body is the
  // likeliest to still be on disk.
  const ordered = [...candidates].sort().reverse();

  let schema: string | null = null;
  let file: string | null = null;
  for (const candidate of ordered.slice(0, SCHEMA_BODY_TRIES)) {
    try {
      const { body } = await readRequestBody(logDir, candidate);
      // SAFETY: the parsed request body again; `arrayField` answers `undefined`
      // for a body whose `tools` is absent or not an array, which is the same
      // candidate-skipped outcome the `Array.isArray` guard produced.
      const tools = arrayField(body as JsonInput, 'tools');
      if (tools === undefined) continue;
      const found = tools.find((t) => stringField(t, 'name') === name);
      if (found === undefined) continue;
      schema = JSON.stringify(found, null, 2);
      file = candidate;
      break;
    } catch {
      // An unreadable or truncated body is one fewer candidate, not a failure:
      // the next-newest request carries the same definition.
    }
  }

  return {
    name,
    schema,
    bytes,
    estTokens,
    requests,
    shareOfToolBytes: toolBytesTotal > 0 ? namedBytesTotal / toolBytesTotal : 0,
    file,
    meta: { days, files, parseErrors, candidates: ordered.length },
  };
}

/**
 * The columns the Threads table orders by, and the values `?sort=` accepts. `size`
 * is the bar column, which draws the same number as `realInput` — it stays its own
 * key so the header a reader clicked is the header that carries the arrow.
 */
export const CONTEXT_SORTS = ['when', 'model', 'realInput', 'systemBytes', 'toolsBytes', 'size'] as const;
export type ContextSort = (typeof CONTEXT_SORTS)[number];
export type ContextSortDir = 'asc' | 'desc';

/** Thread rows in a page when the caller names no `limit`. */
export const CONTEXT_PAGE_SIZE = 100;
/** The most one call may ask for, so `?limit=` cannot ask for the corpus back. */
const CONTEXT_PAGE_MAX = 500;

/** Which slice of the window's threads a call wants, and in what order. */
export interface ContextPageQuery {
  sort: ContextSort;
  dir: ContextSortDir;
  offset: number;
  limit: number;
  /** Plain-text search over the threads' opening prompts; empty matches every thread. */
  q: string;
}

/**
 * One thread's row. Declared in `packages/core` now that a row is a **stored**
 * value — the per-day thread index the window sums — and re-exported here so the
 * route's callers keep importing it from where they always have.
 */
export type { ContextThreadRow };

/** One page of thread rows, echoing back the query that selected it. */
export interface ContextPage extends ContextPageQuery {
  rows: ContextThreadRow[];
  /** Threads in the window, before any search narrowed it. */
  total: number;
  /** Threads the search kept — equal to `total` when there is no search. */
  matched: number;
  /** Threads carrying an opening prompt at all, which is what a search can reach. */
  searchable: number;
}

export interface ContextResponse {
  /**
   * Over the **whole window**, never the page: the tiles and the `top` cap answer
   * for the month, so paging and searching leave them where they were.
   */
  summary: ContextAggregates;
  page: ContextPage;
  meta: { days: number; files: number; parseErrors: number };
}

/** Model reads best ascending; every other column leads with its largest. */
function defaultDir(sort: ContextSort): ContextSortDir {
  return sort === 'model' ? 'asc' : 'desc';
}

function clampInt(raw: string | number | null | undefined, fallback: number, min: number, max: number): number {
  if (raw === null || raw === undefined || raw === '') return fallback;
  const n = Math.floor(Number(raw));
  if (!Number.isFinite(n)) return fallback;
  return Math.min(Math.max(n, min), max);
}

/**
 * A page request as the query string states it, clamped. An unreadable column, a
 * negative offset or a limit past {@link CONTEXT_PAGE_MAX} falls back instead of
 * erroring: a page is a view of the window, and the default view is always answerable.
 */
export function contextPageQuery(
  raw: {
    sort?: string | null;
    dir?: string | null;
    offset?: string | number | null;
    limit?: string | number | null;
    q?: string | null;
  } = {},
): ContextPageQuery {
  const sort = CONTEXT_SORTS.find((s) => s === raw.sort) ?? 'when';
  return {
    sort,
    dir: raw.dir === 'asc' || raw.dir === 'desc' ? raw.dir : defaultDir(sort),
    offset: clampInt(raw.offset, 0, 0, Number.MAX_SAFE_INTEGER),
    limit: clampInt(raw.limit, CONTEXT_PAGE_SIZE, 1, CONTEXT_PAGE_MAX),
    q: (raw.q ?? '').trim(),
  };
}

/** Signed comparison for a column, ascending. */
function compareThreads(a: ContextThreadRow, b: ContextThreadRow, sort: ContextSort): number {
  switch (sort) {
    case 'when':
      return a.firstTimestamp.localeCompare(b.firstTimestamp);
    case 'model':
      return a.models.join(' ').localeCompare(b.models.join(' '));
    case 'systemBytes':
      return a.systemBytes - b.systemBytes;
    case 'toolsBytes':
      return a.toolsBytes - b.toolsBytes;
    default:
      return a.realInput - b.realInput;
  }
}

/**
 * Sidecars read with `includeFile: true`, reduced to the context entries that
 * parsed. A sidecar with no `__file` handle has nothing to drill into, so it is
 * dropped.
 */
function toContextEntries(sidecars: readonly unknown[]): ContextEntry[] {
  const entries: ContextEntry[] = [];
  for (const s of sidecars) {
    // SAFETY: these sidecars come from a `includeFile: true` read of the same
    // stream, so each is a parsed audit document; one with no string `__file`
    // has no body to drill into and is dropped, as the doc comment says.
    const file = stringField(s as JsonInput, '__file');
    const entry = file ? toContextEntry(s, file) : null;
    if (entry) entries.push(entry);
  }
  return entries;
}

/**
 * One reporting day, reduced to the `ContextDayAggregate` a window sums —
 * through the two-level cache, so a day that can no longer change is read from
 * the corpus once and then never again.
 *
 * The read is deliberately the *day's* two halves rather than a window of one
 * day, because the live half's file count is the stability signal: a reporting
 * day the live directory still holds part of is mid-rotation, and is recomputed
 * on every read rather than cached under a key that would have to be invalidated.
 * `baselineDayDigest` above draws the same line in the same place.
 *
 * `orderByTimestamp` because the day's order fixes every tie-break
 * {@link mergeContextDays} then has to reproduce — and the read can seek it, since
 * `request.timestamp` is indexed and the two halves merge in one linear pass.
 *
 * `omitTools` because a `ContextEntry` reads `request.toolCount` and never the
 * per-tool list: the substrate would otherwise fetch and group every tool schema
 * of the day to build an array nothing here opens.
 */
async function contextDay(logDir: string, date: string, now: Date, source: SidecarSource): Promise<StoredContextDay> {
  const key: ContextDayKey = { logDir, date, source };
  const hit = cachedContextDay(key);
  if (hit) return hit;

  const perFile = { includeFile: true, omitTools: true, orderByTimestamp: true } as const;
  const [archived, live] = await Promise.all([
    source.readArchivedDay(logDir, date, perFile),
    source.readSidecars(logDir, { ...perFile, date }, now),
  ]);
  // Archived half first on a tie, which is the order `readWindow` merges them in.
  const sidecars = mergeByTimestamp(archived.sidecars, live.sidecars);

  const read = toContextEntries(sidecars);
  const threadIds = read.map((e) => e.threadId).filter((id): id is string => id !== null);
  const prompts = await source.readRootPrompts(logDir, threadIds);
  const entries = attachContextPrompts(read, prompts);

  const day: StoredContextDay = {
    aggregate: contextDayAggregate(entries),
    files: archived.files + live.files,
    parseErrors: archived.parseErrors + live.parseErrors,
  };
  return cacheContextDay(key, now, day, live.files === 0);
}

/**
 * Context-size analytics over the last `days` days: average / median / max real
 * input tokens, plus the largest requests (each with a `file` handle for the
 * drill-down). Reads only `.audit.json` sidecars — same cost as the trends view.
 *
 * Each entry also carries the text a person typed to open its thread, so the
 * table can be searched by what was asked for. That costs one extra read per
 * distinct thread in the window.
 *
 * **The window is read as its days, not as a span.** A reporting day that has
 * closed can no longer gain a request, so its `ContextDayAggregate` is computed
 * once and kept — in this process and in a `context_day` row every later process
 * reads instead of recomputing. Only the day in progress, and any day the live
 * directory still holds part of, is reduced again. What used to be a scan of every
 * sidecar in the window on **every** request — and the table repeats the request
 * for a sort click, a page click and a search keystroke — is now a scan of one
 * day, summed with rows already on disk.
 *
 * **The window is summarized whole and shipped by the page.** The prompt search,
 * the order and the slice happen here over the summed thread index, and the answer
 * carries one page of thread rows. `summary` is deliberately outside the page: it
 * is the aggregate over every request in the window, so the average, the median,
 * the peak and the ten-row `top` do not move when a reader sorts, searches or
 * pages.
 */
export async function buildContext(
  logDir: string,
  days: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
  page: ContextPageQuery = contextPageQuery(),
): Promise<ContextResponse> {
  // Exactly the days `readWindow` would have composed for this span, oldest
  // first — which is the order every tie-break in the merge is fixed against.
  const span = windowDays({ sinceDays: days }, now);
  const read = await Promise.all(span.map((date) => contextDay(logDir, date, now, source)));

  const { aggregates, rows } = mergeContextDays(read.map((d) => d.aggregate));
  const files = read.reduce((n, d) => n + d.files, 0);
  const parseErrors = read.reduce((n, d) => n + d.parseErrors, 0);

  const searchable = rows.filter((r) => r.prompt !== null).length;
  const matched = page.q ? rows.filter((r) => promptMatches(r.prompt, page.q)) : rows;
  const ordered = [...matched].sort((a, b) => {
    const diff = compareThreads(a, b, page.sort);
    return page.dir === 'asc' ? diff : -diff;
  });

  return {
    summary: aggregates,
    page: {
      ...page,
      rows: ordered.slice(page.offset, page.offset + page.limit),
      total: rows.length,
      matched: matched.length,
      searchable,
    },
    meta: { days, files, parseErrors },
  };
}

/**
 * One reporting day of context work, answered on its own.
 *
 * {@link buildContext} sums the days a window covers and ships the total; this ships one
 * term of that sum, so a caller widens a window by asking only for the days it lacks. The
 * fold is `mergeContextDays` in `packages/core`, pure and runnable in a browser.
 */
export interface ContextDayResponse {
  /** The reporting day this answers for, resolved — a caller that named none reads it here. */
  date: string;
  /**
   * The server's own vouch that the day can no longer change: earlier than the day `now`
   * falls in, *and* with none of it left in the live directory — exactly the condition
   * {@link cacheContextDay} keeps a day under. Only a vouched day may be held forever.
   */
  closed: boolean;
  aggregate: ContextDayAggregate;
  /**
   * The oldest reporting day the corpus holds — the all-time window's floor, resolved
   * from the backing (`resolveAllDays`) and not computable in a browser. With
   * {@link ContextDayResponse.date} it composes the span of any window.
   *
   * **Answered only on the day in progress**, and `null` on a dated response. The floor
   * is corpus-scoped rather than day-scoped, so carrying it on a day a caller is told it
   * may keep forever would pin a floor that retention can move. The open day is the one
   * response nothing may cache, which makes it the only one that can state it — and it
   * is the day every window contains, so a caller pays nothing extra to read it.
   */
  since: string | null;
  meta: { files: number; parseErrors: number };
}

/**
 * One reporting day's aggregate, through the same two-level cache the window route
 * reads. `date` omitted means the day in progress, which is the one day that is never
 * cached at either level and the one a caller has to re-ask for.
 */
export async function buildContextDay(
  logDir: string,
  date: string | undefined,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
  archiveDir?: string,
): Promise<ContextDayResponse> {
  const day = date ?? today(now);
  const [stored, since] = await Promise.all([
    contextDay(logDir, day, now, source),
    // Only the open day pays for the floor, and only it reports one — see `since` above.
    date === undefined ? source.oldestDay(logDir, { archiveDir }) : Promise.resolve(null),
  ]);
  return {
    date: day,
    // The cache entry *is* the vouch: `cacheContextDay` writes only for a closed day the
    // live directory holds none of, so this asks the memo rather than restating it.
    closed: cachedContextDay({ logDir, date: day, source }) !== undefined,
    aggregate: stored.aggregate,
    since,
    meta: { files: stored.files, parseErrors: stored.parseErrors },
  };
}

/**
 * The reporting days a {@link buildContextDay} response reads: the one day it answers for,
 * and nothing else — this is one term of the window's sum, not the window. An unpinned
 * response carries the day in progress, which keeps it recomputing on every capture.
 *
 * The corpus floor `since` rides on that same response and is deliberately not covered: a
 * request that just landed is never older than the oldest day on record.
 */
export function contextDayDays(date: string | undefined, now: Date): ReadonlySet<string> {
  return new Set([date ?? today(now)]);
}

/**
 * {@link buildContextDay} under a rebuild scope — the same skip {@link buildSummaryScoped}
 * makes, over {@link contextDayDays}. A single day covers less than any other stream here,
 * so a tick on a neighbouring day costs a subscriber nothing.
 */
export async function buildContextDayScoped(
  scope: RebuildScope,
  logDir: string,
  date: string | undefined,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
  archiveDir?: string,
): Promise<ContextDayResponse | null> {
  if (!rebuildNeeded(scope, contextDayDays(date, now))) return null;
  return buildContextDay(logDir, date, now, source, archiveDir);
}

export interface ContextThreadResponse {
  threadId: string;
  /** Every captured request of the thread in the window, oldest first. */
  entries: ContextEntry[];
  /** What the person typed to open the thread; null when it recorded none. */
  prompt: string | null;
  /** The thread's requests priced at each one's own model rates. */
  cost: CostSummary;
  /**
   * `files` counts **this thread's** captured requests in the window, not the
   * window's — the read is by thread id now, so there is no count of the rest of
   * the span to report. `parseErrors` is 0 for the same reason: a file that would
   * not parse names no thread, so it is never one of this thread's.
   */
  meta: { days: number; files: number; parseErrors: number };
}

/**
 * One thread's captured requests, oldest first. Matches on thread id alone rather
 * than through {@link sessionContextEntries}'s session-id fallback, which spans a
 * whole agent family and would hand a parent's requests to a subagent's page.
 *
 * **Read as a thread, not as a window.** `readThreadWindow` asks the backing for
 * this thread's rows, which the substrate answers off `request_thread_idx`; only
 * a backing without that index falls back to reading the span and filtering it.
 * The entry filter below stays as the seam's guarantee restated — it is what
 * makes "thread id alone" true of this function whatever the backing returned.
 *
 * A thread with no requests in the window answers an empty list, not a 404.
 */
export async function buildContextThread(
  logDir: string,
  threadId: string,
  days: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<ContextThreadResponse> {
  const { sidecars, files, parseErrors } = await readThreadWindow(
    logDir,
    threadId,
    { sinceDays: days, includeFile: true },
    now,
    source,
  );
  const mine = toContextEntries(sidecars)
    .filter((e) => e.threadId === threadId)
    .sort((a, b) => a.timestamp.localeCompare(b.timestamp));
  const prompts = await source.readRootPrompts(logDir, mine.length ? [threadId] : []);
  const entries = attachContextPrompts(mine, prompts);
  const priced = sidecars.filter((s): s is AuditSidecar => isAuditSidecar(s) && s.session?.threadId === threadId);
  return {
    threadId,
    entries,
    prompt: entries.find((e) => e.prompt)?.prompt ?? null,
    cost: summarizeCost(priced),
    meta: { days, files, parseErrors },
  };
}

/**
 * The reporting days a {@link buildContextThread} response reads: its whole `?days=`
 * window, since a thread's requests are spread across it rather than pinned to one day.
 *
 * Never the empty set that would rule every tick out — `parseDays` resolves an all-time
 * window to a concrete count before a route sees it.
 */
export function contextThreadDays(days: number, now: Date): ReadonlySet<string> {
  return new Set(windowDays({ sinceDays: days }, now));
}

/**
 * {@link buildContextThread} under a rebuild scope — the same skip
 * {@link buildContextDayScoped} makes, over {@link contextThreadDays}.
 *
 * **The day scope is the cheap half, not the whole of the scoping.** A capture for an
 * unrelated thread lands on the same reporting day as this thread's, and no test over days
 * separates them: a file name carries the proxy's UTC timestamp, while the thread id lives
 * inside the sidecar. The exact test is therefore the read — {@link readThreadWindow} asks
 * the backing for *this thread's* rows off `request_thread_idx`, one indexed read, so an
 * unrelated capture rebuilds byte-identically and the SSE writer's dedupe drops the frame.
 * What the scope buys is the tick ruled out with no read at all: one outside the window.
 */
export async function buildContextThreadScoped(
  scope: RebuildScope,
  logDir: string,
  threadId: string,
  days: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<ContextThreadResponse | null> {
  if (!rebuildNeeded(scope, contextThreadDays(days, now))) return null;
  return buildContextThread(logDir, threadId, days, now, source);
}

/**
 * What every body-reading drill-down answers when retention has evicted the body
 * it would have parsed. A normal terminal state, not an error: the sidecar is
 * kept, so only the verbatim text is gone.
 */
export interface EvictedBodyResponse {
  file: string;
  evicted: true;
  /** The archived day the sidecar was filed under; `null` if it is still live. */
  day: string | null;
  /** The window bodies are kept for, so the UI can name it rather than assume it. */
  retentionDays: number;
  /** Everything the audit sidecar retains; `null` only if it is unreadable. */
  retained: AuditSidecar | null;
}

/**
 * Turn a location into the evicted response, or throw for `missing` (a 404).
 * Returns `null` when the body is readable and the caller should just read it.
 *
 * `compressed` counts as readable: the body is packed into its day's bundle,
 * not gone, and `readRequestBody` unpacks it. Matching the readable statuses
 * rather than falling through is what stops a packed body being reported as
 * permanently gone on every drill-down at once.
 */
async function evictedOr404(
  logDir: string,
  file: string,
  location: RequestBodyLocation,
): Promise<EvictedBodyResponse | null> {
  if (location.status === 'present' || location.status === 'compressed') return null;
  if (location.status === 'missing') throw new Error(`request file not found: ${file}`);
  return {
    file,
    evicted: true,
    day: location.day,
    retentionDays: resolveRetentionDays(),
    retained: await readRetainedSidecar(logDir, file, location.dir),
  };
}

export interface ContextDetailPresent {
  file: string;
  evicted: false;
  breakdown: RequestBreakdown;
  /** Full request JSON, pretty-printed (possibly truncated). */
  raw: string;
  truncated: boolean;
}

export type ContextDetailResponse = ContextDetailPresent | EvictedBodyResponse;

/**
 * The "why was it so large?" drill-down for one captured request: its
 * system/tools/message breakdown plus the raw request JSON. Reads exactly one
 * `.request.txt`, from the live directory or its archived day. `file` is validated
 * in {@link locateRequestBody}. Answers {@link EvictedBodyResponse} once retention
 * has evicted the body.
 */
export async function buildContextDetail(logDir: string, file: string): Promise<ContextDetailResponse> {
  const location = await locateRequestBody(logDir, file);
  const evicted = await evictedOr404(logDir, file, location);
  if (evicted) return evicted;

  const { body, raw, truncated } = await readRequestBody(logDir, file);
  return { file, evicted: false, breakdown: analyzeRequestBody(body), raw, truncated };
}

export interface ContextMessagePresent {
  file: string;
  evicted: false;
  message: RequestMessageDetail;
}

export type ContextMessageResponse = ContextMessagePresent | EvictedBodyResponse;

/**
 * The full content of one conversation message from a captured request. Reads
 * exactly one `.request.txt` (via {@link readRequestBody}, which validates
 * `file`) and slices out message `index`. The parsed body is always complete
 * even when the drill-down's raw JSON was truncated, so any message resolves.
 * Throws a labelled error the server maps to 404 when `index` is out of range.
 */
export async function buildContextMessage(
  logDir: string,
  file: string,
  index: number,
): Promise<ContextMessageResponse> {
  const location = await locateRequestBody(logDir, file);
  const evicted = await evictedOr404(logDir, file, location);
  if (evicted) return evicted;

  const { body } = await readRequestBody(logDir, file);
  const message = extractRequestMessage(body, index);
  if (!message) throw new Error(`message index out of range: ${index}`);
  return { file, evicted: false, message };
}

export interface ContextToolPresent {
  file: string;
  evicted: false;
  tool: RequestToolDetail;
}

export type ContextToolResponse = ContextToolPresent | EvictedBodyResponse;

/**
 * The full schema of one tool from a captured request. Reads exactly one
 * `.request.txt` (via {@link readRequestBody}, which validates `file`) and
 * slices out tool `index`. The parsed body is always complete even when the
 * drill-down's raw JSON was truncated, so any tool resolves. Throws a labelled
 * error the server maps to 404 when `index` is out of range.
 */
export async function buildContextTool(logDir: string, file: string, index: number): Promise<ContextToolResponse> {
  const location = await locateRequestBody(logDir, file);
  const evicted = await evictedOr404(logDir, file, location);
  if (evicted) return evicted;

  const { body } = await readRequestBody(logDir, file);
  const tool = extractRequestTool(body, index);
  if (!tool) throw new Error(`tool index out of range: ${index}`);
  return { file, evicted: false, tool };
}

export interface ProjectsResponse {
  projects: ProjectSummary[];
  meta: { projectsDir: string; total: number };
}

/** Every Claude Code project that has a `memory/` dir, with its memory count. */
export async function buildProjects(projectsDir: string): Promise<ProjectsResponse> {
  const projects = await listProjects(projectsDir);
  return { projects, meta: { projectsDir, total: projects.length } };
}

export interface ProjectMemoriesResponse {
  project: string;
  files: MemoryFileSummary[];
  meta: { total: number };
}

/** The `*.md` memory files for one project. `project` is validated downstream. */
export async function buildProjectMemories(projectsDir: string, project: string): Promise<ProjectMemoriesResponse> {
  const files = await listProjectMemories(projectsDir, project);
  return { project, files, meta: { total: files.length } };
}

export interface MemoryResponse {
  memory: MemoryDetail;
}

/** One memory file's full contents. `project`/`name` are validated downstream. */
export async function buildMemory(projectsDir: string, project: string, name: string): Promise<MemoryResponse> {
  return { memory: await readMemory(projectsDir, project, name) };
}

/** One job directory, plus whether the transcripts it is writing are still moving. */
export interface JobRow extends JobSummary {
  /**
   * The verdict across every transcript sharing this job's session id. `unknown` when
   * none matched — the job may predate the proxy, or run somewhere it never saw.
   */
  liveness: BranchLiveness;
  /** How many transcripts that verdict is drawn from. */
  threads: number;
}

export interface JobsResponse {
  jobs: JobRow[];
  meta: {
    jobsDir: string;
    total: number;
    /** How many are in a `busy` state right now — the job's own word for itself. */
    running: number;
    /**
     * How many have a transcript still being appended to. Distinct from {@link running}:
     * a job that died mid-write still claims to be `working`.
     */
    live: number;
    /** Directories with no readable `state.json` — scratch space outliving its job. */
    husks: number;
    /** Files across every job, and their total bytes. */
    files: number;
    bytes: number;
  };
}

/**
 * Every background job directory on the device, newest activity first, each joined to
 * the transcripts its session wrote.
 *
 * The directories themselves are a device view rather than a traffic one — Claude Code's
 * own scratch space, which never passes through the proxy. The join answers "is this
 * still going": `state.json` stops updating the moment the job dies, while the transcript
 * is written from outside it.
 */
export async function buildJobs(
  jobsDir: string,
  logDir: string,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<JobsResponse> {
  const [listed, sessions] = await Promise.all([listJobs(jobsDir), source.listSessionGraphs(logDir)]);

  // A session id owns the root transcript and every subagent under it, so the job's
  // verdict is that whole family rolled up.
  const bySession = new Map<string, BranchLiveness[]>();
  for (const session of livenessOf(sessions, now)) {
    if (!session.sessionId) continue;
    const family = bySession.get(session.sessionId);
    if (family) family.push(session.liveness);
    else bySession.set(session.sessionId, [session.liveness]);
  }

  const jobs: JobRow[] = listed.map((job) => {
    const family = (job.sessionId && bySession.get(job.sessionId)) || [];
    return { ...job, liveness: familyLiveness(family), threads: family.length };
  });

  return {
    jobs,
    meta: {
      jobsDir,
      total: jobs.length,
      running: jobs.filter((j) => jobStateTone(j.state) === 'busy').length,
      live: jobs.filter((j) => j.liveness.state === 'running').length,
      husks: jobs.filter((j) => !j.stateReadable).length,
      files: jobs.reduce((sum, j) => sum + j.files, 0),
      bytes: jobs.reduce((sum, j) => sum + j.bytes, 0),
    },
  };
}

export interface JobResponse {
  job: JobSummary;
  /** The job directory as a folder tree, directories before files. */
  tree: JobTreeNode[];
  meta: { entries: number; truncated: boolean };
}

/** One job's state plus its folder tree. `id` is validated downstream. */
export async function buildJob(jobsDir: string, id: string): Promise<JobResponse> {
  const { job, tree } = await readJob(jobsDir, id);
  return { job, tree: tree.tree, meta: { entries: tree.entries, truncated: tree.truncated } };
}

export interface JobFileResponse {
  file: JobFileDetail;
}

/** One file inside a job directory, for the pretty/raw viewer. Both params are
 * validated downstream, where the path is also confirmed to stay inside the job. */
export async function buildJobFile(jobsDir: string, id: string, file: string): Promise<JobFileResponse> {
  return { file: await readJobFile(jobsDir, id, file) };
}

export interface JobDeleteResponse {
  deleted: JobDeleteResult;
  /** The listing as it stands after the delete. */
  jobs: JobsResponse;
}

/**
 * Delete one job directory from disk, then hand back the refreshed listing. `id` is
 * validated downstream, which also refuses a still-running job and a symlinked directory.
 */
export async function buildJobDelete(
  jobsDir: string,
  logDir: string,
  id: string,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<JobDeleteResponse> {
  const deleted = await deleteJob(jobsDir, id);
  return { deleted, jobs: await buildJobs(jobsDir, logDir, now, source) };
}

export interface SessionsResponse {
  sessions: SessionSummary[];
  meta: { sessionsDir: string; total: number };
}

/** Every session transcript the proxy has written, newest first. */
export async function buildSessions(logDir: string, source: SidecarSource = fileSource): Promise<SessionsResponse> {
  const sessions = await source.listSessions(logDir);
  return { sessions, meta: { sessionsDir: `${logDir}/sessions`, total: sessions.length } };
}

/** A transcript with its liveness verdict attached — the builders' working shape. */
interface LiveSessionGraph extends SessionGraph {
  liveness: BranchLiveness;
}

/**
 * One transcript in the graph index, plus whether it is still being written to. Thin:
 * the node stream stays behind `/api/sessions/graph/nodes`, which serves the canvased
 * family, so the 4 s index poll carries a `steps` count instead of every step.
 */
export interface SessionGraphRow extends Omit<SessionGraph, 'nodes'> {
  /** Steps appended so far — the length of the node stream this row omits. */
  steps: number;
  liveness: BranchLiveness;
}

export interface SessionsGraphResponse {
  sessions: SessionGraphRow[];
  meta: { sessionsDir: string; total: number };
}

/**
 * Take each transcript's liveness verdict against one `now`. The parent is the only
 * witness to a subagent finishing (see `BranchActivity.reported`), so each branch is
 * judged with its own link, which `listSessionGraphs` has already reconstructed.
 */
function livenessOf(sessions: readonly SessionGraph[], now: Date): LiveSessionGraph[] {
  return sessions.map((session) => ({
    ...session,
    liveness: branchLiveness({ lastActivity: session.modified, nodes: session.nodes, reported: session.reported }, now),
  }));
}

/**
 * Every session transcript's index row, newest first — feeds the live graph's 4 s poll.
 * Deliberately without the node streams, which were 96.7% of the payload while the canvas
 * draws one family at a time: those load per family from `buildSessionGraphNodes`. `now`
 * is a parameter rather than read inside, so the same corpus answers identically twice;
 * the two backings are compared that way (`parity.ts`).
 */
export async function buildSessionsGraph(
  logDir: string,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SessionsGraphResponse> {
  const sessions = livenessOf(await source.listSessionGraphs(logDir), now).map(({ nodes, ...row }) => ({
    ...row,
    steps: nodes.length,
  }));
  return { sessions, meta: { sessionsDir: `${logDir}/sessions`, total: sessions.length } };
}

/** One branch's liveness, flattened for a reader who wants the verdict and nothing else. */
export interface SessionLivenessRow {
  threadId: string;
  sessionId: string | null;
  /** The most human name the transcript offers, falling back to the thread id. */
  name: string;
  /** The transcript that spawned this one, or null at top level. */
  parentThreadId: string | null;
  agentType: string | null;
  depth: number;
  /** Steps appended so far — how far along the branch is. */
  steps: number;
  liveness: BranchLiveness;
}

export interface SessionsLivenessResponse {
  threads: SessionLivenessRow[];
  meta: {
    /** When the verdicts were taken — every `idleMs` is measured from here. */
    at: string;
    quietAfterMs: number;
    total: number;
    running: number;
    quiet: number;
    finished: number;
    unknown: number;
  };
}

/**
 * Every branch's liveness verdict, live branches first — the terminal-readable answer to
 * "is that dispatch still going?", so a stalled parent can ask without a browser. Flatter
 * still than `/api/sessions/graph`'s index rows: verdicts alone, sorted live-first.
 */
export async function buildSessionsLiveness(
  logDir: string,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SessionsLivenessResponse> {
  const sessions = livenessOf(await source.listSessionGraphs(logDir), now);

  const threads: SessionLivenessRow[] = sessions.map((session) => ({
    threadId: session.threadId,
    sessionId: session.sessionId,
    name: sessionDisplayName(session),
    parentThreadId: session.parentThreadId,
    agentType: session.agentType,
    depth: session.depth,
    steps: session.nodes.length,
    liveness: session.liveness,
  }));

  // Anything still possibly alive floats to the top; within a state, newest write first.
  const rank = { running: 0, quiet: 1, unknown: 2, finished: 3 } satisfies Record<BranchLiveness['state'], number>;
  threads.sort(
    (a, b) =>
      rank[a.liveness.state] - rank[b.liveness.state] ||
      (b.liveness.lastActivity ?? '').localeCompare(a.liveness.lastActivity ?? '') ||
      a.threadId.localeCompare(b.threadId),
  );

  const count = (state: BranchLiveness['state']) => threads.filter((t) => t.liveness.state === state).length;
  return {
    threads,
    meta: {
      at: now.toISOString(),
      quietAfterMs: QUIET_AFTER_MS,
      total: threads.length,
      running: count('running'),
      quiet: count('quiet'),
      finished: count('finished'),
      unknown: count('unknown'),
    },
  };
}

export type SessionNodeTextsResponse = SessionNodeTexts;

/**
 * The untruncated text behind one session's truncated node lines. Kept off the
 * polling `/api/sessions/graph`, where it would dwarf the gists. `id` is validated
 * downstream.
 */
export async function buildSessionNodeTexts(
  logDir: string,
  id: string,
  source: SidecarSource = fileSource,
): Promise<SessionNodeTextsResponse> {
  return source.readSessionNodeTexts(logDir, id);
}

export interface SessionResponse {
  session: SessionDetail;
}

/** One session transcript's full contents. `id` is validated downstream. */
export async function buildSession(
  logDir: string,
  id: string,
  source: SidecarSource = fileSource,
): Promise<SessionResponse> {
  return { session: await source.readSession(logDir, id) };
}

export interface SessionErrorsResponse {
  threadId: string;
  meta: SessionMeta;
  errors: LinkedSessionError[];
}

/**
 * Every errored tool result in one session, re-linked to its task and tool call, and
 * where possible to the request message that holds the failed turn. Reuses
 * {@link readSession}, which validates `id` and maps to 400/404.
 *
 * An error the session's captures can't account for comes back with no link rather
 * than failing the page.
 */
export async function buildSessionErrors(
  logDir: string,
  id: string,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SessionErrorsResponse> {
  const { meta, content } = await source.readSession(logDir, id);
  const errors = parseSessionErrors(content);
  const { requests } = await resolveSessionRequests(logDir, meta, now, source);
  const links = await linkErrorsToRequests(logDir, requests, errors);

  return { threadId: id, meta, errors: errors.map((error, i) => ({ ...error, link: links[i] ?? null })) };
}

/**
 * How many request bodies one errors page will open — a busy session captures hundreds,
 * each up to megabytes of JSON. See {@link requestsToScan} for which ones.
 */
const MAX_ERROR_REQUEST_SCANS = 6;

/**
 * Find the request message behind each error. Each body links whichever errors it can
 * and later ones only fill the gaps, so different errors can point at different
 * requests, and the scan stops once every error has a home.
 */
async function linkErrorsToRequests(
  logDir: string,
  requests: readonly ContextEntry[],
  errors: readonly SessionError[],
): Promise<(SessionErrorLink | null)[]> {
  const links: (SessionErrorLink | null)[] = errors.map(() => null);
  if (errors.length === 0) return links;

  for (const request of requestsToScan(requests)) {
    const sites = await readRequestErrorSites(logDir, request.file);
    if (sites.length === 0) continue;

    const found = linkRequestErrors(errors, sites);
    let unlinked = 0;
    for (let i = 0; i < links.length; i += 1) {
      const messageIndex = found[i];
      if (links[i] === null && messageIndex != null) links[i] = { file: request.file, messageIndex };
      if (links[i] === null) unlinked += 1;
    }
    if (unlinked === 0) break;
  }
  return links;
}

/**
 * Which of a session's requests to open: the peak, then an even walk along the
 * session's timeline.
 *
 * Taking the largest few instead is the wrong shape: the biggest bodies cluster at the
 * end of a run and, once a session has compacted, are precisely the ones that have
 * dropped its early failures — on a 193-request session the only body still holding the
 * first error ranked 43rd by size. Errors are spread through a session, so sampling its
 * timeline reaches them in far fewer reads. The peak leads as the body most likely to
 * carry a turn at all.
 */
export function requestsToScan(requests: readonly ContextEntry[]): ContextEntry[] {
  if (requests.length === 0) return [];

  const byTime = [...requests].sort((a, b) => a.timestamp.localeCompare(b.timestamp));
  const picked = [requests.reduce((max, e) => (e.realInput > max.realInput ? e : max))];
  const take = (entry: ContextEntry): void => {
    if (!picked.some((p) => p.file === entry.file)) picked.push(entry);
  };

  const samples = MAX_ERROR_REQUEST_SCANS - 1;
  for (let i = 1; i <= samples; i += 1) take(byTime[Math.round((i / samples) * (byTime.length - 1))]!);

  // A set inside the budget repeats samples, so the rest of the timeline fills the
  // spare reads. Order stays peak-first, the same shape a large set is scanned in.
  if (requests.length <= MAX_ERROR_REQUEST_SCANS) for (const entry of byTime) take(entry);
  return picked;
}

/** A captured request's errored tool results, or none when the body has gone or won't parse. */
async function readRequestErrorSites(logDir: string, file: string): Promise<RequestErrorSite[]> {
  try {
    const { body } = await readRequestBody(logDir, file);
    return deriveRequestErrors(body);
  } catch {
    return [];
  }
}

export interface SessionBreakdownResponse extends SessionContextPeak {
  threadId: string;
  /** The Claude Code session id the requests were matched on; null if the transcript has none. */
  sessionId: string | null;
  meta: { files: number; parseErrors: number };
}

/**
 * Every request sent under a session's id, plus the largest of them and the sidecar
 * counts behind the scan. Reads from the session's start date onward — a session's
 * requests never predate it — or the whole log when it has no start. A transcript with
 * no session id has nothing to match on and scans nothing.
 */
async function resolveSessionRequests(
  logDir: string,
  meta: SessionMeta,
  now: Date,
  source: SidecarSource,
): Promise<
  SessionContextPeak & { sessionId: string | null; requests: ContextEntry[]; files: number; parseErrors: number }
> {
  const sessionId = meta.sessionId;
  if (!sessionId) {
    return { sessionId: null, requests: [], requestCount: 0, peak: null, files: 0, parseErrors: 0 };
  }

  const since = (meta.started && reportDay(meta.started)) || undefined;
  const { sidecars, files, parseErrors } = await readWindow(logDir, { since, includeFile: true }, now, source);
  const entries = toContextEntries(sidecars);

  return {
    sessionId,
    requests: sessionContextEntries(entries, sessionId, meta.threadId),
    ...sessionContextPeak(entries, sessionId, meta.threadId),
    files,
    parseErrors,
  };
}

/**
 * The captured request a session links to for its breakdown: the largest one sent
 * under its session id.
 */
export async function buildSessionBreakdown(
  logDir: string,
  id: string,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SessionBreakdownResponse> {
  const { meta } = await source.readSession(logDir, id);
  const { sessionId, requestCount, peak, files, parseErrors } = await resolveSessionRequests(logDir, meta, now, source);

  return { threadId: id, sessionId, requestCount, peak, meta: { files, parseErrors } };
}

export interface SessionSuggestionsResponse {
  buckets: SessionBucket[];
  meta: { sessionsDir: string; sessions: number; buckets: number };
}

/**
 * Every ten-session window, newest first, with what its transcripts say about
 * reaching the same outcome in fewer steps. Recomputed from every transcript on
 * each call — there is no backfill state to keep in sync.
 */
export async function buildSessionSuggestions(
  logDir: string,
  source: SidecarSource = fileSource,
): Promise<SessionSuggestionsResponse> {
  const sessions = await source.listSessionGraphs(logDir);
  const buckets = sessionSuggestionBuckets(sessions);
  return {
    buckets,
    meta: { sessionsDir: `${logDir}/sessions`, sessions: sessions.length, buckets: buckets.length },
  };
}

export interface SessionSuggestionBucketResponse {
  bucket: SessionBucket;
  /** The transcripts it covers, oldest first — the drill-down's session list. */
  sessions: SessionSummary[];
  /** What the bucket's peak requests are made of, and what repeats across them. */
  breakdown: BucketBreakdownSummary;
  /** Suggestions the breakdown supports that the transcripts alone cannot. */
  breakdownSuggestions: SessionSuggestion[];
  meta: { files: number; parseErrors: number; requestsMissing: number };
}

/**
 * One bucket's drill-down: its suggestions, the sessions behind them, and the
 * Request Breakdown patterns that recur across those sessions' largest captured
 * requests. Each session contributes at most one request (its peak), so the
 * pattern roll-up compares like with like and reads at most ten request bodies.
 * Throws a labelled error the server maps to 404 when `index` names no bucket.
 */
export async function buildSessionSuggestionBucket(
  logDir: string,
  index: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SessionSuggestionBucketResponse> {
  const graphs = await source.listSessionGraphs(logDir);
  const bucket = sessionSuggestionBuckets(graphs).find((b) => b.index === index);
  if (!bucket) throw new Error(`suggestion bucket not found: ${index}`);

  const byThread = new Map(graphs.map((g) => [g.threadId, g]));
  // Bucket order is the authority on which sessions belong and in what order.
  const sessions = bucket.threadIds
    .map((id) => byThread.get(id))
    .filter((g): g is (typeof graphs)[number] => !!g)
    .map(({ nodes: _nodes, ...row }) => row);

  // A session's requests never predate it, so the earliest start bounds the scan.
  const since = (bucket.startedFirst && reportDay(bucket.startedFirst)) || undefined;
  const { sidecars, files, parseErrors } = await readWindow(logDir, { since, includeFile: true }, now, source);
  const entries = toContextEntries(sidecars);

  const peaks = sessions
    .map((s) => ({ threadId: s.threadId, peak: sessionContextPeak(entries, s.sessionId, s.threadId).peak }))
    .filter((p): p is { threadId: string; peak: ContextEntry } => !!p.peak);

  const inputs: BucketBreakdownInput[] = [];
  for (const { threadId, peak } of peaks) {
    try {
      const { body } = await readRequestBody(logDir, peak.file);
      inputs.push({ threadId, file: peak.file, realInput: peak.realInput, breakdown: analyzeRequestBody(body) });
    } catch {
      // The sidecar outlived its captured body (retention) — the rest still summarizes.
    }
  }

  const breakdown = summarizeBreakdownPatterns(inputs);
  return {
    bucket,
    sessions,
    breakdown,
    breakdownSuggestions: suggestFromBreakdown(breakdown),
    meta: { files, parseErrors, requestsMissing: sessions.length - inputs.length },
  };
}

export interface SuggestionStatusResponse {
  rows: SuggestionStatusRow[];
  meta: {
    /** Where the flags are stored. */
    statusFile: string;
    /** Bucket indexes that exist, ascending — what a range can name. */
    buckets: number[];
    /** Bucket indexes the caller asked for that don't exist, if any. */
    missing: number[];
    /** Row counts per flag, over the rows returned. */
    counts: Record<SuggestionStatus, number>;
    /** Row counts per recurrence state, over the rows returned. */
    recurrences: Record<SuggestionRecurrence, number>;
    /**
     * Bucket counts per judgement state, over **every** bucket rather than the rows
     * returned: how much of the corpus is unadjudicated is not a fact about the slice.
     */
    bucketStates: Record<BucketJudgementState, number>;
  };
}

/**
 * The lean status list: every suggestion in the requested buckets with its flag,
 * oldest bucket first. This is the list an agent reads to find what is still
 * `pending` in a range of buckets without pulling each bucket's full drill-down —
 * the row carries only what it takes to decide and the handle to mark it after.
 *
 * `buckets` omitted means every bucket; `statuses` omitted means all three flags;
 * `recurrences` omitted means all four states. `detail` adds each suggestion's
 * detail, evidence and sources — what a caller about to act on one needs, at the
 * cost of a much larger response.
 */
export async function buildSuggestionStatus(
  logDir: string,
  filter: {
    buckets?: readonly number[];
    statuses?: readonly SuggestionStatus[];
    recurrences?: readonly SuggestionRecurrence[];
    detail?: boolean;
  } = {},
  source: SidecarSource = fileSource,
): Promise<SuggestionStatusResponse> {
  // Only the *derived* half goes through the seam. The status store is authored
  // state, so it stays a JSON file read directly on both sides of parity.
  const [sessions, store] = await Promise.all([source.listSessionGraphs(logDir), readSuggestionStatusStore(logDir)]);
  const buckets = sessionSuggestionBuckets(sessions);
  const existing = buckets.map((b) => b.index).sort((a, b) => a - b);
  const rows = suggestionStatusRows(buckets, store, filter);
  return {
    rows,
    meta: {
      statusFile: resolveSuggestionStatusPath(logDir),
      buckets: existing,
      missing: (filter.buckets ?? []).filter((i) => !existing.includes(i)),
      counts: countSuggestionStatuses(rows),
      recurrences: countSuggestionRecurrences(rows),
      bucketStates: countBucketJudgementStates(bucketJudgements(buckets, store)),
    },
  };
}

export interface SuggestionBucketsResponse {
  buckets: BucketJudgementRow[];
  meta: {
    statusFile: string;
    /** Bucket counts per judgement state, over every bucket that exists. */
    states: Record<BucketJudgementState, number>;
  };
}

/**
 * Every bucket with its complete / judged / dirty state — the list a judge reads to
 * find what is still worth adjudicating. `dirty` narrows it to exactly that: the
 * complete windows with no verdict on record.
 */
export async function buildSuggestionBuckets(
  logDir: string,
  filter: { dirty?: boolean } = {},
  source: SidecarSource = fileSource,
): Promise<SuggestionBucketsResponse> {
  const [sessions, store] = await Promise.all([source.listSessionGraphs(logDir), readSuggestionStatusStore(logDir)]);
  const all = bucketJudgements(sessionSuggestionBuckets(sessions), store);
  return {
    buckets: filter.dirty ? all.filter((b) => b.state === 'dirty') : all,
    // Counted over every bucket: the point of the header is what is left overall.
    meta: { statusFile: resolveSuggestionStatusPath(logDir), states: countBucketJudgementStates(all) },
  };
}

export interface RuleDefectsResponse {
  /** Rules whose dismissal record still reads as live — what there is to act on. */
  defects: RuleDefect[];
  /**
   * Rules the counts indict but whose dismissals all predate a long clean tail. Carried
   * separately rather than mixed in, so a caller that turns defects into work — `/improve`
   * builds task criteria straight from this — cannot re-propose a fix that already shipped.
   */
  stale: RuleDefect[];
  meta: {
    statusFile: string;
    /** Complete buckets the ratios were measured over. */
    buckets: number;
    /** The thresholds that were applied, so a report reads without the source. */
    thresholds: { minDismissedBuckets: number; minDismissedRatio: number; minCleanTailBuckets: number };
  };
}

/**
 * Rules dismissed often enough to indict the rule rather than the window. Pure
 * arithmetic over the store and the recomputed buckets — nothing is cached, so a
 * dismissal recorded a second ago is in the next report.
 */
export async function buildRuleDefects(
  logDir: string,
  source: SidecarSource = fileSource,
): Promise<RuleDefectsResponse> {
  const [sessions, store] = await Promise.all([source.listSessionGraphs(logDir), readSuggestionStatusStore(logDir)]);
  const buckets = sessionSuggestionBuckets(sessions);
  const all = ruleDefects(buckets, store);
  return {
    defects: all.filter((d) => !d.stale),
    stale: all.filter((d) => d.stale),
    meta: {
      statusFile: resolveSuggestionStatusPath(logDir),
      buckets: buckets.filter((b) => b.complete).length,
      thresholds: { ...SUGGESTION_DEFECT_THRESHOLDS },
    },
  };
}

export interface SuggestionStatusUpdateResponse {
  /** The updated rows, re-read through the same join the list uses. */
  rows: SuggestionStatusRow[];
  meta: { statusFile: string; updated: number; unknown: { bucket: number; id: string }[] };
}

/**
 * Set key for a bucket/id pair. Neither a number nor an id can contain a unit
 * separator, so two equal keys mean a genuinely equal pair.
 */
const suggestionKey = (v: { bucket: number; id: string }): string => `${v.bucket}\u001f${v.id}`;

/**
 * Record flags for suggestions. Every update is applied — a suggestion whose rule
 * has since stopped tripping keeps its flag rather than being dropped, so marking
 * something done is not undone by the next recomputation. Updates naming a
 * bucket/id pair no suggestion currently carries are still written, and reported
 * under `unknown` so a typo is visible instead of silent.
 */
export async function applySuggestionStatus(
  logDir: string,
  updates: readonly SuggestionStatusUpdate[],
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SuggestionStatusUpdateResponse> {
  if (updates.length === 0) throw new Error('no suggestion status updates given');
  const store = await updateSuggestionStatusStore(logDir, updates, now);
  const buckets = sessionSuggestionBuckets(await source.listSessionGraphs(logDir));
  const touched = [...new Set(updates.map((u) => u.bucket))];
  const rows = suggestionStatusRows(buckets, store, { buckets: touched });
  const known = new Set(rows.map((r) => suggestionKey(r)));
  return {
    rows: rows.filter((r) => updates.some((u) => u.bucket === r.bucket && u.id === r.id)),
    meta: {
      statusFile: resolveSuggestionStatusPath(logDir),
      updated: updates.length,
      unknown: updates.filter((u) => !known.has(suggestionKey(u))).map((u) => ({ bucket: u.bucket, id: u.id })),
    },
  };
}

/** A judge's verdict on one pass, as the API and the CLI both express it. */
export interface SuggestionJudgeRequest {
  /** The status writes it decided on — the dismissals, and anything else. */
  updates?: readonly SuggestionStatusUpdate[];
  /** The buckets it adjudicated, with the enrichment notes it recorded. */
  judged?: readonly SuggestionJudgementWrite[];
  /**
   * Mark every currently **dirty** bucket judged, with no notes — the line drawn
   * under a backlog of unjudged windows rather than a claim that each was read.
   * Already-clean buckets are left alone, so amnesty can never delete enrichment a
   * judge wrote. Combined with `judged`, the explicit records win.
   */
  amnesty?: boolean;
  /**
   * Thread id of the judging session itself, recorded on every bucket this pass
   * writes along with how many of that bucket's transcripts the thread opened.
   *
   * Optional, and a malformed or unknown id is ignored rather than refused — a
   * verdict is still a verdict without an author. See {@link deriveJudgeProvenance}.
   */
  thread?: string;
}

/**
 * Build the per-bucket provenance envelopes for one judging pass.
 *
 * The *who* is the caller's claim. The *how much* is not: the judging thread's own
 * transcript is on disk like any other, so the count is read back off its recorded
 * tool calls rather than asked for.
 *
 * Returns an empty map when there is no usable thread id — absent provenance, not
 * a zero-coverage indictment.
 */
async function deriveJudgeProvenance(
  logDir: string,
  thread: string | undefined,
  buckets: readonly SessionBucket[],
  sessions: readonly SessionGraph[],
  source: SidecarSource,
): Promise<Map<number, WriteProvenance>> {
  const out = new Map<number, WriteProvenance>();
  if (!isThreadId(thread)) return out;
  const judge = sessions.find((s) => s.threadId === thread);
  if (!judge) {
    // Well-formed but no transcript backs it, so nothing can be counted: the claim
    // alone, with `window`/`opened` absent and reading as unknown.
    for (const bucket of buckets) out.set(bucket.index, { thread });
    return out;
  }
  // The sidecar carries the untruncated argument text behind a gisted tool line; a
  // missing one undercounts a long path rather than failing the whole derivation.
  let texts: Record<number, string> = {};
  try {
    texts = (await source.readSessionNodeTexts(logDir, thread)).texts;
  } catch {
    texts = {};
  }
  for (const bucket of buckets) {
    const opened = transcriptsOpened(judge.nodes, bucket.threadIds, texts, thread);
    out.set(bucket.index, { thread, window: bucket.threadIds.length, opened: opened.length });
  }
  return out;
}

export interface SuggestionJudgeResponse {
  /** The rows in every bucket the verdict touched, re-read through the list's own join. */
  rows: SuggestionStatusRow[];
  /** Those buckets' judgement states after the write. */
  buckets: BucketJudgementRow[];
  meta: {
    statusFile: string;
    /** Status flags written. */
    updated: number;
    /** Buckets recorded as judged. */
    judged: number;
    /** Bucket/id pairs no suggestion currently carries — written anyway, so a typo shows. */
    unknown: { bucket: number; id: string }[];
    /** Bucket counts per judgement state, over every bucket, after the write. */
    states: Record<BucketJudgementState, number>;
  };
}

/**
 * Record a judge's verdict: the dismissals and the per-bucket judgement records, in
 * one atomic file write.
 *
 * Two things are refused rather than recorded:
 *
 * - **A corpus that cannot be bucketed stably.** A session with no `started` shifts
 *   every bucket boundary after it, so verdicts already on file would come to
 *   describe sessions they never examined. {@link assertJudgeableCorpus} names them.
 * - **An incomplete bucket.** A partial window still gains sessions, so a verdict
 *   against it is a verdict against evidence that has not finished arriving.
 */
export async function applySuggestionJudge(
  logDir: string,
  request: SuggestionJudgeRequest,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SuggestionJudgeResponse> {
  const sessions = await source.listSessionGraphs(logDir);
  assertJudgeableCorpus(sessions);
  const buckets = sessionSuggestionBuckets(sessions);
  const complete = new Map(buckets.filter((b) => b.complete).map((b) => [b.index, b]));

  const explicit = request.judged ?? [];
  // Amnesty covers only the *dirty* buckets. A clean one is already judged, and
  // re-recording it with no notes would delete enrichment a judge actually wrote —
  // amnesty draws a line under a backlog, it does not overwrite verdicts.
  const store0 = await readSuggestionStatusStore(logDir);
  const judged: SuggestionJudgementWrite[] = request.amnesty
    ? [
        ...[...complete.values()]
          .filter((b) => bucketJudgementState(b, store0) === 'dirty' && !explicit.some((w) => w.bucket === b.index))
          .map((b) => ({ bucket: b.index })),
        ...explicit,
      ]
    : [...explicit];
  const updates = request.updates ?? [];
  if (judged.length === 0 && updates.length === 0) throw new Error('nothing to judge: no updates and no buckets');

  // Both halves are refused on the same ground, so check them together and name
  // every offending bucket at once rather than one per retry.
  const partial = [...new Set([...judged.map((w) => w.bucket), ...updates.map((u) => u.bucket)])]
    .filter((i) => !complete.has(i))
    .sort((a, b) => a - b);
  if (partial.length > 0) {
    throw new Error(
      `refusing to judge incomplete bucket${partial.length === 1 ? '' : 's'} ${partial.join(', ')}: ` +
        `only a window holding its full ${SESSION_BUCKET_SIZE} sessions has membership that cannot still change`,
    );
  }

  // Derived after the refusals above, so a pass that will be rejected never pays to
  // read the judge's transcript. An explicit `by` on a write wins: the caller may be
  // replaying a verdict it did not itself reach.
  const attribution = await deriveJudgeProvenance(
    logDir,
    request.thread,
    judged.map((w) => complete.get(w.bucket)).filter((b): b is SessionBucket => b !== undefined),
    sessions,
    source,
  );
  const attributed = judged.map((write) => {
    const by = write.by ?? attribution.get(write.bucket);
    return by ? { ...write, by } : write;
  });

  const store = await judgeSuggestionStatusStore(logDir, { updates, judged: attributed }, now);
  const touched = [...new Set([...judged.map((w) => w.bucket), ...updates.map((u) => u.bucket)])];
  const rows = suggestionStatusRows(buckets, store, { buckets: touched });
  const known = new Set(rows.map((r) => suggestionKey(r)));
  const states = bucketJudgements(buckets, store);
  return {
    rows,
    buckets: states.filter((b) => touched.includes(b.bucket)),
    meta: {
      statusFile: resolveSuggestionStatusPath(logDir),
      updated: updates.length,
      judged: judged.length,
      unknown: updates.filter((u) => !known.has(suggestionKey(u))).map((u) => ({ bucket: u.bucket, id: u.id })),
      states: countBucketJudgementStates(states),
    },
  };
}

export interface IdeasResponse {
  /** Oldest first — the order the ledger was decided in. */
  rows: IdeaEntry[];
  meta: {
    /** Where the ledger is stored. */
    file: string;
    /** Row counts per status, over the rows returned. */
    counts: Record<IdeaStatus, number>;
    /**
     * Row counts per area, over the **whole** ledger rather than the rows
     * returned, and including every seed area at zero.
     *
     * Beside `counts` rather than inside it: `counts` describes the view, this
     * describes the ledger the view is a slice of. The tab strip needs the latter,
     * since a tab must say how many rows it holds while a *different* tab is
     * selected.
     */
    areas: IdeaAreaCounts;
    /** Entries on the whole ledger, so a filtered view still says how much it hid. */
    total: number;
  };
}

/**
 * The ideas ledger over HTTP — the read half of what `pnpm --filter @agent-proxy/claude-server ideas
 * list` prints.
 *
 * Takes no `SidecarSource` and is not shadowed, unlike
 * {@link buildSuggestionStatus}: an idea is *authored*, existing only in
 * `ideas.json`, so there is no derived half to compare across the parity seam.
 * Nothing here reads the suggestion store.
 *
 * A ledger that exists but does not parse throws — see `readIdeasStore` — and
 * the route lets that surface as a 500 rather than answering with an empty
 * ledger a caller would re-propose everything into.
 */
export async function buildIdeas(filter: IdeaFilter = {}): Promise<IdeasResponse> {
  const store = await readIdeasStore();
  const rows = ideaRows(store, filter);
  return {
    rows,
    meta: {
      file: resolveIdeasPath(),
      counts: countIdeaStatuses(rows),
      areas: countIdeaAreas(ideaRows(store)),
      total: Object.keys(store.ideas).length,
    },
  };
}

/**
 * The statuses a browser may set.
 *
 * `proposed` is the undo: it restores an idea to unsigned-off without erasing
 * the entry or its note. `shipped` carries the PR url as its note and is refused
 * without one, exactly as `ideas mark -s shipped` is. Which entries may take it
 * is `canShipIdea`, checked against the stored status in {@link applyIdeaStatus}.
 *
 * `claimed` is the one status still absent, and for a reason a note cannot fix:
 * it is not a decision a person makes but a registration that something has
 * started building, and it must carry a holder a second run can recognise. A
 * mark carries no holder, so setting it here would park the idea for the whole
 * TTL under nobody. Claiming from the dashboard goes through
 * {@link applyIdeaClaim}, which names one.
 */
export const BROWSER_IDEA_STATUSES = ['proposed', 'accepted', 'rejected', 'shipped'] as const;

export interface IdeasStatusResponse {
  /** The entries the write touched, as they now stand. */
  rows: IdeaEntry[];
  meta: {
    file: string;
    updated: string[];
    /** Slugs no entry carries. Nothing was written for these — a mark on an absent slug is a typo. */
    unknown: string[];
    /** Row counts per status over the whole ledger, so a card can say what `/improve` will pick up. */
    counts: Record<IdeaStatus, number>;
    total: number;
  };
}

/**
 * Adjudicate ideas from the dashboard. Every refusal is enforced here rather
 * than in the route, so the HTTP contract cannot drift from the CLI's:
 *
 * - **`claimed` is refused**, per {@link BROWSER_IDEA_STATUSES} — it needs a
 *   holder, which is {@link applyIdeaClaim}.
 * - **A `rejected` mark with no note is refused.** The reason is the ledger's
 *   dedupe record, and an empty one looks like a decision while carrying nothing
 *   a later reader can act on.
 * - **A `shipped` mark with no note is refused** for the sibling reason: the note
 *   *is* the PR url, and `shipped` with none is a claim about something landing
 *   with nothing to check it against.
 * - **A `shipped` mark is refused on a status `canShipIdea` does not allow** —
 *   the one check needing the stored entry rather than the mark, at the cost of
 *   a read the write is about to make again.
 */
export async function applyIdeaStatus(
  marks: readonly IdeaMark[],
  now: Date = new Date(),
): Promise<IdeasStatusResponse> {
  if (marks.length === 0) throw new Error('no idea marks given');
  // SAFETY: `BROWSER_IDEA_STATUSES` is a `const` tuple of `IdeaStatus` members,
  // so widening it to an array of that union forgets only *which* members it
  // holds — which is exactly what `includes` needs to be asked about a status
  // from outside the tuple.
  const settableHere = BROWSER_IDEA_STATUSES as readonly IdeaStatus[];
  for (const mark of marks) {
    if (!settableHere.includes(mark.status)) {
      throw new Error(
        `${mark.status} cannot be set from the dashboard (${BROWSER_IDEA_STATUSES.join(', ')} only): ` +
          'a claim names the run that is building the idea, so it is taken by `ideas claim --by <holder>`; ' +
          'mark it accepted to release one',
      );
    }
    if (mark.status === 'rejected' && !mark.note?.trim()) {
      throw new Error(
        `rejecting ${mark.slug} needs a reason: it is the ledger's record of why, and what stops the idea being re-proposed`,
      );
    }
    if (mark.status === 'shipped' && !mark.note?.trim()) {
      throw new Error(`shipping ${mark.slug} needs the PR url as its note: \`shipped\` is a claim about what landed`);
    }
  }

  // Read once for the whole batch, and refuse it whole rather than half-applied.
  const shipping = marks.filter((mark) => mark.status === 'shipped');
  if (shipping.length > 0) {
    const store = await readIdeasStore();
    for (const mark of shipping) {
      const current = ideaOf(store, mark.slug);
      // An absent slug writes nothing and is reported under `unknown`, as ever.
      if (!current || canShipIdea(current.status)) continue;
      throw new Error(
        current.status === 'shipped'
          ? `${mark.slug} is already shipped, and shipped is terminal — nothing un-ships work that landed`
          : `${mark.slug} is ${current.status}, and only an accepted or claimed idea may be shipped: shipping one nobody signed off would record work against an idea that was never agreed to`,
      );
    }
  }

  const result = await markIdeasInStore(marks);
  const touched = new Set(result.updated);
  const all = ideaRows(result.store);
  return {
    rows: all.filter((row) => touched.has(row.slug)),
    meta: {
      file: result.file,
      updated: result.updated,
      unknown: result.unknown,
      // Over the whole ledger rather than the rows returned: what is still awaiting a
      // sign-off is not a fact about the write that just happened.
      counts: countIdeaStatuses(all),
      total: all.length,
    },
  };
}

/** What a dashboard claim did, in the shape a status write answers in, plus its refusals. */
export interface IdeasClaimResponse {
  /** The entries now claimed, as they stand. */
  rows: IdeaEntry[];
  meta: {
    file: string;
    claimed: string[];
    /** Left exactly as they were, with the holder that refused them — never an error. */
    refused: IdeaClaimRefusal[];
    unknown: string[];
    counts: Record<IdeaStatus, number>;
    total: number;
  };
}

/**
 * Claim an idea from the dashboard — the other direction out of a release.
 *
 * **The holder is required and is not invented here**: a blank one would park
 * the idea for the six-hour TTL under nobody. The optional `pr` is the url the
 * claim carries; a release drops the claim outright, so neither it nor the
 * previous holder survives to be restored, and both are re-entered.
 *
 * A refusal is **returned rather than thrown**, matching `applyIdeaClaims` and
 * the CLI: a live holder is an answer the page shows, not a failed request.
 */
export async function applyIdeaClaim(
  claims: readonly IdeaClaimRequest[],
  now: Date = new Date(),
): Promise<IdeasClaimResponse> {
  if (claims.length === 0) throw new Error('no idea claims given');
  for (const claim of claims) {
    if (!claim.by.trim()) {
      throw new Error(
        `claiming ${claim.slug} needs a holder: a branch, a run id, a person — whatever a second run can read and recognise as not itself`,
      );
    }
  }

  const result = await claimIdeasInStore(claims);
  const touched = new Set(result.claimed);
  const all = ideaRows(result.store);
  return {
    rows: all.filter((row) => touched.has(row.slug)),
    meta: {
      file: result.file,
      claimed: result.claimed,
      refused: result.refused,
      unknown: result.unknown,
      counts: countIdeaStatuses(all),
      total: all.length,
    },
  };
}

/** The entries an edit touched, plus the area counts the tab strip re-renders from. */
export interface IdeasEditResponse {
  rows: IdeaEntry[];
  meta: {
    file: string;
    updated: string[];
    /** Slugs no entry carries. Nothing was written for these. */
    unknown: string[];
    /** Over the whole ledger, so a re-file updates both tabs' counts at once. */
    areas: IdeaAreaCounts;
    total: number;
  };
}

/**
 * Re-file an idea from the dashboard — the only write that changes an area, and
 * deliberately not part of {@link applyIdeaStatus}: a decision must never move an
 * idea between tabs as a side effect.
 *
 * Both refusals live here rather than in the route, matching `applyIdeaStatus`, so
 * the HTTP contract cannot drift from `ideas file`'s. The shape check is this
 * one's; the `command-gap` containment refusal surfaces through
 * `applyIdeaFilings`.
 */
export async function applyIdeaArea(
  filings: readonly IdeaFiling[],
  now: Date = new Date(),
): Promise<IdeasEditResponse> {
  if (filings.length === 0) throw new Error('no idea filings given');
  for (const filing of filings) {
    if (!isIdeaArea(filing.area)) {
      throw new Error(`${filing.area} is not a kebab-case area (a-z, 0-9, single dashes)`);
    }
  }
  return editResponse(await fileIdeasInStore(filings));
}

/**
 * Write a comment on an idea. The comment is a person's own words about a
 * proposal and is **overwritten** on each edit, never appended; `''` clears it.
 * It is not `note`, which stays the rejection reason or the shipped PR url.
 */
export async function applyIdeaComment(
  comments: readonly IdeaComment[],
  now: Date = new Date(),
): Promise<IdeasEditResponse> {
  if (comments.length === 0) throw new Error('no idea comments given');
  for (const comment of comments) {
    // Typed as `string`, but the value arrives in an HTTP body, so the check is
    // a real one: `jsonString` answers `undefined` for anything else.
    if (jsonString(comment.text) === undefined) throw new Error(`${comment.slug} needs a comment, as text`);
  }
  return editResponse(await commentIdeasInStore(comments));
}

/** The shared tail of both edits: the touched rows, plus ledger-wide area counts. */
function editResponse(result: IdeaEditResult & { file: string }): IdeasEditResponse {
  const touched = new Set(result.updated);
  const all = ideaRows(result.store);
  return {
    rows: all.filter((row) => touched.has(row.slug)),
    meta: {
      file: result.file,
      updated: result.updated,
      unknown: result.unknown,
      areas: countIdeaAreas(all),
      total: all.length,
    },
  };
}

/** One transcript's steps, re-read from the captured request that carries them whole. */
export interface SessionThreadNodes {
  threadId: string;
  /** Sidecar base name of the request the nodes came from — the Request breakdown handle. */
  file: string;
  /** How many messages that request carried, i.e. how deep a snapshot this is. */
  messageCount: number;
  nodes: SessionNode[];
}

/** One family thread's transcript node stream — the gisted steps the graph index omits. */
export interface SessionThreadTranscript {
  threadId: string;
  nodes: SessionNode[];
}

export interface SessionGraphNodesResponse {
  rootThreadId: string;
  /** Every thread in the canvased family, walk order, each with its transcript nodes. */
  transcripts: SessionThreadTranscript[];
  /** Only the threads a captured request could be found for; the rest keep their transcript. */
  threads: SessionThreadNodes[];
  meta: { files: number; parseErrors: number; requestsRead: number; capped: boolean };
}

/**
 * How many captured requests one family scan will read and parse. Each is a whole request
 * body, so the cap bounds a graph load; the scan is newest-first, so the budget goes to the
 * window the family was active in.
 */
const MAX_FAMILY_REQUESTS = 60;

/**
 * The step streams for a canvased session and every subagent under it. `transcripts` is the
 * family's gisted node streams straight off the transcripts — the graph index omits them, so
 * the canvas reads them from here. `threads` is the untruncated view: scan the sidecars
 * carrying the family's session ids newest-first, hash each body back to the thread that
 * produced it, and keep the richest snapshot per thread. Threads with no captured request
 * left go unlisted there, and the caller keeps their transcript nodes.
 */
export async function buildSessionGraphNodes(
  logDir: string,
  id: string,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SessionGraphNodesResponse> {
  const graphs = await source.listSessionGraphs(logDir);
  const byId = new Map(graphs.map((g) => [g.threadId, g]));
  if (!byId.has(id)) throw new Error(`session not found: ${id}`);

  // The canvased session plus every descendant — one agent family.
  const family = new Set<string>();
  const walk = (threadId: string) => {
    if (family.has(threadId)) return;
    family.add(threadId);
    for (const kid of byId.get(threadId)?.childThreadIds ?? []) walk(kid);
  };
  walk(id);

  const transcripts: SessionThreadTranscript[] = [...family].map((t) => ({
    threadId: t,
    nodes: byId.get(t)?.nodes ?? [],
  }));

  const sessionIds = new Set([...family].map((t) => byId.get(t)?.sessionId).filter((s): s is string => !!s));
  if (sessionIds.size === 0) {
    return {
      rootThreadId: id,
      transcripts,
      threads: [],
      meta: { files: 0, parseErrors: 0, requestsRead: 0, capped: false },
    };
  }

  // A family's requests never predate its earliest transcript, and `readSidecars`
  // narrows by *reporting* day, so the floor is derived on that clock too.
  const starts = [...family].map((t) => byId.get(t)?.started).filter((s): s is string => !!s);
  const since = (starts.length > 0 && reportDay(starts.sort()[0]!)) || undefined;

  const { sidecars, files, parseErrors } = await readWindow(logDir, { since, includeFile: true }, now, source);
  const candidates = toContextEntries(sidecars)
    .filter((e) => e.sessionId !== null && sessionIds.has(e.sessionId))
    .sort((a, b) => b.timestamp.localeCompare(a.timestamp))
    .slice(0, MAX_FAMILY_REQUESTS);

  const best = new Map<string, SessionThreadNodes>();
  let requestsRead = 0;
  for (const entry of candidates) {
    let body: unknown;
    try {
      ({ body } = await readRequestBody(logDir, entry.file));
    } catch {
      continue; // request log rotated away or never landed — the sidecar still counts
    }
    requestsRead += 1;

    // SAFETY: `readRequestBody` returns `JSON.parse` output for the captured
    // request, so the body is inside `JsonValue`. `arrayField` answers
    // `undefined` unless `messages` is an array — and a non-array `messages`
    // hashed to no thread and counted zero before, which is what `undefined`
    // does here too.
    const messages = arrayField(body as JsonInput, 'messages');
    const threadId = threadIdForBody(entry.sessionId, messages);
    if (!threadId || !family.has(threadId)) continue;

    const messageCount = messages?.length ?? 0;
    const prev = best.get(threadId);
    if (prev && prev.messageCount >= messageCount) continue;
    best.set(threadId, { threadId, file: entry.file, messageCount, nodes: deriveSessionNodes(body) });
  }

  return {
    rootThreadId: id,
    transcripts,
    threads: [...best.values()],
    meta: { files, parseErrors, requestsRead, capped: candidates.length === MAX_FAMILY_REQUESTS },
  };
}

export interface SkimResponse {
  date: string;
  skim: SkimDigest;
  /**
   * `bodiesEvicted` counts the sidecars here whose `.request.txt` is gone. Skim
   * parses bodies for the last user turn, so an evicted one otherwise reads as a
   * request that never had any text.
   */
  meta: { files: number; parseErrors: number; bodiesEvicted: number };
}

export async function buildSkim(
  logDir: string,
  date?: string,
  now: Date = new Date(),
  archiveDir?: string,
  source: SidecarSource = fileSource,
): Promise<SkimResponse> {
  const day = date ?? today(now);
  const { sidecars, files, parseErrors, bodiesEvicted } = await daySidecars(logDir, day, now, source, archiveDir, {
    includeSkimRequests: true,
  });
  const skim = computeSkimDigest(sidecars, { date: day, topN: 50 });
  return { date: day, skim, meta: { files, parseErrors, bodiesEvicted: bodiesEvicted ?? 0 } };
}

export interface SkimTrendResponse {
  digests: SkimDigest[];
  topKeys: SkimKeyTotals[];
  /**
   * `bodiesEvicted` as in {@link SkimResponse}, across the whole window. On the
   * substrate it is a sum over the `request_path` column, not a `stat` per row.
   */
  meta: { days: number; files: number; parseErrors: number; bodiesEvicted: number };
}

export async function buildSkimTrend(
  logDir: string,
  days: number,
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<SkimTrendResponse> {
  const { sidecars, files, parseErrors, bodiesEvicted } = await readWindow(
    logDir,
    { sinceDays: days, includeSkimRequests: true },
    now,
    source,
  );
  const topKeys = computeSkimDigest(sidecars, { date: `${days}d`, topN: 50 }).topKeys;
  return {
    digests: skimDigestsByDay(sidecars),
    topKeys,
    meta: { days, files, parseErrors, bodiesEvicted: bodiesEvicted ?? 0 },
  };
}

/** A pull request as the list carries it: everything except the description. */
export type PullRequestListRow = Omit<PullRequestRow, 'body'>;

export interface PullRequestsResponse {
  /** `owner/name` the rows were read from; null when the checkout has no GitHub remote. */
  repo: string | null;
  /** Newest first — the page orders them into the tree itself. No `body`; see the type. */
  prs: PullRequestListRow[];
  /**
   * A setup gap phrased for the page — no `gh`, not signed in, no remote — rather than
   * a 500. Null on success.
   */
  error: string | null;
  /** Sessions that worked on each PR, keyed by number — absent when none did. */
  sessions: PrSessionIndex;
  /**
   * Where `main` sits and what runs beside it. Computed here rather than on the page
   * because the lanes need real commit ancestry, which only the ref store has.
   */
  mainHistory: MainHistoryGraph;
  /** Whether this checkout's own `main` still agrees with origin, and what would fix it. */
  localMain: LocalDivergence;
  /** Why the rail may be out of date — a failed ref fetch, not a failed page. */
  refError: string | null;
  meta: { fetchedAt: string; cached: boolean; total: number; limit: number };
}

/**
 * The project's pull requests, straight from `gh`, each tied back to the sessions that
 * worked on it — plus where `main` is standing among them.
 *
 * Still a read: the ref fetch behind `mainHistory` writes refs into the checkout's ref
 * store and nothing else, and every route that moves anything is a POST of its own.
 */
export async function buildPullRequests(
  logDir: string,
  repoDir: string = resolveRepoDir(),
  limit: number = DEFAULT_PR_LIMIT,
  source: SidecarSource = fileSource,
): Promise<PullRequestsResponse> {
  const { repo, prs, error, fetchedAt, cached, refError } = await servePullRequests(logDir, repoDir, limit);
  // `repoDir` is the key the transcript scan stores its results under.
  const sessions = await readPrSessions(logDir, prs, repoDir, source);
  const [mainHistory, localMain] = await Promise.all([
    readMainHistory(repoDir, mainPositions(prs)),
    readLocalDivergence(repoDir),
  ]);
  return {
    repo,
    // The one place the body is dropped; every layer above, and the stored document, keep it.
    prs: prs.map(({ body: _body, ...row }) => row),
    error,
    sessions,
    mainHistory,
    localMain,
    refError,
    meta: { fetchedAt, cached, total: prs.length, limit },
  };
}

/** The description of one pull request, for the drawer that is showing it. */
export interface PullRequestBodyResponse {
  number: number;
  /** Verbatim markdown, or null when it could not be read — `error` says why. */
  body: string | null;
  /** Whether it came off the stored row rather than a fresh `gh pr view`. */
  cached: boolean;
  /** A setup gap phrased for the drawer, as the list's own `error` is. Null on success. */
  error: string | null;
}

/** One pull request's description, by number — what `/api/pull-requests` leaves out. */
export function buildPullRequestBody(
  logDir: string,
  number: number,
  repoDir: string = resolveRepoDir(),
): Promise<PullRequestBodyResponse> {
  return servePullRequestBody(logDir, repoDir, number);
}

/**
 * Move `origin/main` to a merged pull request's landing commit.
 *
 * The whole safety argument lives in `slideMain`: pin what is being left behind, then
 * move with a lease against the sha the page displayed.
 */
export const buildMainHistorySlide = (body: JsonObject, repoDir: string = resolveRepoDir()) =>
  slideMain(repoDir, { expectedMain: body.expectedMain, target: body.target });

/** Point this checkout's `main` back at `origin/main`, which `git pull` will not do. */
export const buildMainHistorySyncLocal = (body: JsonObject, repoDir: string = resolveRepoDir()) =>
  syncLocal(repoDir, { preserve: body.preserve });

/** Hide a line from the page — a marker ref, never a deletion of the pin. */
export const buildMainHistoryHide = (body: JsonObject, repoDir: string = resolveRepoDir()) =>
  setLineHidden(repoDir, { sha: body.sha, hidden: body.hidden });

export interface WithheldResponse {
  /** The device settings file the deny-list was read from (device-specific). */
  settingsPath: string;
  settingsReadable: boolean;
  report: WithheldReport;
  /** `claude*` launch aliases from the shell rc, the raw flags each parses, and
   * their net effective tool posture (cross-referencing the device deny list +
   * disable keys). Launch flags never reach the proxy, so this is computed from
   * settings precedence, not verified against traffic like the deny rules. */
  launchAliases: {
    rcPath: string;
    rcReadable: boolean;
    aliases: LaunchAlias[];
    posture: LaunchAliasPosture;
  };
  meta: { days: number; files: number; parseErrors: number };
}

/**
 * The device's withheld-tools policy: which tool schemas `~/.claude/settings.json`
 * keeps out of every request, cross-referenced with the last `days` of traffic
 * so we can confirm each is actually absent. This is a policy/verification view,
 * hence a window rather than a single day. Also surfaces the `claude*` launch
 * aliases from the shell rc, which withhold tools per-launch via
 * `--disallowedTools` (declarative — not traffic-verified).
 */
export async function buildWithheld(
  logDir: string,
  days: number,
  settingsPath: string = resolveSettingsPath(),
  now: Date = new Date(),
  source: SidecarSource = fileSource,
): Promise<WithheldResponse> {
  // The traffic half goes through the seam; the device settings and the shell rc
  // are authored files outside `logs/`, read the same way by both backings.
  const [{ sidecars, files, parseErrors }, settings, launchAliases] = await Promise.all([
    readWindow(logDir, { sinceDays: days }, now, source),
    readDeviceSettings(settingsPath),
    readLaunchAliases(),
  ]);
  const report = withheldReport(sidecars, settings.denyRules, settings.enabledDisableKeys);
  const posture = computeAliasPosture(launchAliases.aliases, settings.denyRules, settings.enabledDisableKeys);
  return {
    settingsPath: settings.settingsPath,
    settingsReadable: settings.readable,
    report,
    launchAliases: { ...launchAliases, posture },
    meta: { days, files, parseErrors },
  };
}

export interface HooksPluginsResponse {
  /** The device settings file the hooks/plugins were read from. */
  settingsPath: string;
  settingsReadable: boolean;
  /** Configured hook commands, flattened from `settings.json` `hooks`. */
  hooks: HookRow[];
  /** Configured plugins, from `settings.json` `enabledPlugins`. */
  plugins: PluginRow[];
  /** Per `claude*` launch alias, whether user hooks/plugins are expected to load. */
  loadExpectations: AliasLoadExpectation[];
  /** The shell rc the launch aliases were read from (for the expectations section). */
  launchRcPath: string;
  launchRcReadable: boolean;
}

/**
 * The device's hooks & plugins configuration inventory, plus which launch modes are
 * expected to load them. Config view, not runtime: hooks have no API footprint, so
 * the proxy can't confirm one fired — only what `~/.claude/settings.json` declares.
 * Load expectations reuse the launch-alias posture.
 */
export async function buildHooksPlugins(settingsPath: string = resolveSettingsPath()): Promise<HooksPluginsResponse> {
  const [settings, launchAliases] = await Promise.all([readDeviceSettings(settingsPath), readLaunchAliases()]);
  const posture = computeAliasPosture(launchAliases.aliases, settings.denyRules, settings.enabledDisableKeys);
  return {
    settingsPath: settings.settingsPath,
    settingsReadable: settings.readable,
    hooks: flattenHooks(settings.hooks),
    plugins: normalizePlugins(settings.enabledPlugins),
    loadExpectations: hookPluginLoadExpectations(posture),
    launchRcPath: launchAliases.rcPath,
    launchRcReadable: launchAliases.rcReadable,
  };
}

export interface SystemPromptResponse {
  prompt: SystemPromptDoc;
  /** Ceiling the save route enforces, so the editor can show it before a refusal. */
  maxBytes: number;
}

/**
 * The device system prompt — `~/.claude/CLAUDE.md` as it is on disk right now.
 * A device view, not a traffic one: nothing here comes from the captured logs.
 */
export async function buildSystemPrompt(promptPath: string = resolveSystemPromptPath()): Promise<SystemPromptResponse> {
  const file = await readSystemPromptFile(promptPath);
  return {
    prompt: summarizeSystemPrompt({
      path: file.promptPath,
      exists: file.exists,
      text: file.text,
      modified: file.modified,
    }),
    maxBytes: SYSTEM_PROMPT_MAX_BYTES,
  };
}

export interface SystemPromptUpdateResponse extends SystemPromptResponse {
  /** The `.bak` holding the previous contents, or null on the save that created the file. */
  backupPath: string | null;
}

/**
 * Replace the device system prompt with `text` and answer with a fresh read of the
 * file, not an echo. Invalid input throws before anything is written.
 *
 * `expectedModified` is the mtime the caller last read. When it is sent and the file
 * no longer carries it the save is refused, rather than overwriting an edit nobody
 * has seen. Omitting it writes regardless.
 */
export async function buildSystemPromptUpdate(
  promptPath: string,
  text: JsonInput,
  expectedModified?: JsonInput,
): Promise<SystemPromptUpdateResponse> {
  const parsedText = parseSystemPromptText(text);
  const expected = parseSystemPromptExpectedModified(expectedModified);
  if (expected !== undefined) {
    const current = await readSystemPromptFile(promptPath);
    if (current.modified !== expected) {
      throw new Error(
        `system prompt changed on disk since it was read: expected ${expected ?? 'no file'}, found ${current.modified ?? 'no file'}`,
      );
    }
  }
  const written = await writeSystemPromptFile(promptPath, parsedText);
  return {
    prompt: summarizeSystemPrompt({
      path: written.promptPath,
      exists: written.exists,
      text: written.text,
      modified: written.modified,
    }),
    maxBytes: SYSTEM_PROMPT_MAX_BYTES,
    backupPath: written.backupPath,
  };
}

export interface CliInternalsResponse {
  bundle: CliBundleInfo;
  functions: CliFunctionEntry[];
  meta: {
    /** How many catalogue rows resolved against this version, and how many did not. */
    resolved: number;
    missing: number;
    /** Time the resolving pass took, or null when this answer came from cache. */
    durationMs: number | null;
  };
}

/**
 * The CLI internals index: every catalogued function, resolved against the bundle
 * this machine has installed right now.
 *
 * The identifiers are minified and change between releases, so a row's identity is
 * its signal, not its name — the name is an output of this call. A row whose signal
 * is gone comes back with `missing` set rather than with the previous version's source.
 */
export async function buildCliInternals(bundlePath?: string | null): Promise<CliInternalsResponse> {
  const { bundle, functions, durationMs } = await readCliCatalogue(bundlePath);
  return {
    bundle,
    functions,
    meta: {
      resolved: functions.filter((f) => f.missing === null).length,
      missing: functions.filter((f) => f.missing !== null).length,
      durationMs,
    },
  };
}

export interface CliFunctionResponse {
  bundle: CliBundleInfo;
  function: CliFunctionEntry;
  /** The function's text out of the bundle, verbatim — null when the row did not resolve. */
  source: string | null;
}

/**
 * One catalogued function, with its source read back out of the bundle at the offset
 * the index pass recorded. Throws a labelled error the server maps to 404 when the id
 * is not in the catalogue; a row that is catalogued but unresolved is a 200 with a
 * null source.
 */
export async function buildCliFunction(id: string, bundlePath?: string | null): Promise<CliFunctionResponse> {
  const { bundle, functions } = await readCliCatalogue(bundlePath);
  const entry = functions.find((f) => f.id === id);
  if (!entry) throw new Error(`cli function not found: ${id}`);
  const source =
    bundle.path === null || entry.missing !== null ? null : await readCliFunctionSource(entry, bundle.path);
  return { bundle, function: entry, source };
}

/**
 * The proxy's request-filter inventory: what `proxy/proxy.ts` strips from every
 * request before forwarding. A static config view — these edits have no
 * per-request variation and can't be configured out of the CLI, so the proxy is
 * the only place they happen. Sourced from `PROXY_FILTER_INVENTORY` in core, which
 * mirrors the proxy's runtime constants.
 */
export function buildFilters(now: Date = new Date()): FiltersResponse {
  return { generatedAt: now.toISOString(), filters: PROXY_FILTER_INVENTORY };
}

export interface CommandsResponse {
  commands: CommandSummary[];
  meta: { commandsDir: string; storePath: string; runs: number; installed: number };
}

/**
 * The `/commands` index. Rows come from the installed catalogue unioned with every
 * command the store has runs for, so a command that a `/sync` removed keeps its history
 * instead of taking it off the page.
 */
export async function buildCommands(
  logDir: string,
  commandsDir: string,
  source: SidecarSource = fileSource,
): Promise<CommandsResponse> {
  const [installed, runs] = await Promise.all([listInstalledCommands(commandsDir), source.readCommandRuns(logDir)]);
  return {
    commands: summarizeCommands(installed, runs),
    meta: {
      commandsDir,
      storePath: `${logDir}/commands/runs.jsonl`,
      runs: runs.length,
      installed: installed.length,
    },
  };
}

/**
 * One run as the command page lists it: everything the scatter and the run list need,
 * without the per-turn series or the per-step breakdown, which only the detail view
 * reads and which dominate a record's size.
 */
export interface CommandRunListItem {
  /** The record's key, and the run route's param — see `runKey`. */
  runId: string;
  /** Set when this run was invoked by another; the row links back to it. */
  parentRunId: string | null;
  parentCommand: string | null;
  threadId: string;
  command: string;
  args: string;
  flags: string[];
  prompt: string;
  commandHash: string | null;
  model: string | null;
  started: string | null;
  ended: string | null;
  outcome: CommandRun['outcome'];
  interruption: CommandRun['interruption'];
  reachedEnd: boolean;
  totals: CommandRun['totals'];
  /** Which rules fired, for the run list's badges. The details stay on the run page. */
  patterns: CommandPattern['id'][];
  /** The furthest declared step anything was attributed to, or null. */
  lastStep: string | null;
  meta: CommandRun['meta'];
}

/** Where the command file's content changed between two consecutive runs — the `/sync` marker. */
export interface CommandHashMarker {
  /** The first run that ran under the new hash. */
  at: string;
  hash: string | null;
  previous: string | null;
}

export interface CommandResponse {
  command: string;
  installed: boolean;
  /** The catalogue as installed now — the spine the funnel and the stacked bar use. */
  steps: CommandStep[];
  commandHash: string | null;
  /** The installed file's markdown, byte for byte — null once the command is gone. */
  source: string | null;
  /** Every flag any run used, for the facet control. Unfiltered by the current facet. */
  flags: string[];
  /** The facet actually applied. */
  appliedFlags: string[];
  runs: CommandRunListItem[];
  /** What the filtered runs delegate to, most-used first. Empty before schema 4. */
  agentTypes: AgentTypeUsage[];
  stepReach: StepReach[];
  patterns: PatternFrequency[];
  hashMarkers: CommandHashMarker[];
  /** Per-run work and duration, **oldest first** — `runs` is newest-first for the list. */
  profile: CommandRunProfile[];
  meta: {
    totalRuns: number;
    filteredRuns: number;
    /** Runs in `profile` whose duration came off the wider bracket rather than the request span. */
    wallMeasuredRuns: number;
  };
}

/**
 * One command's page: its runs as scatter points, the drop-off funnel and stacked
 * tokens-by-step over them, and how often each pattern fires across them.
 *
 * `flags` narrows which runs are aggregated — the facet answers "is `--sub` cheaper than
 * inline?" without splitting the command into per-flag variants, so the flag list and
 * the hash markers are always computed over *all* of the command's runs. Throws a
 * labelled error the server maps to 404 when neither the catalogue nor the store knows
 * the name.
 */
export async function buildCommand(
  logDir: string,
  commandsDir: string,
  command: string,
  flags: readonly string[] = [],
  source: SidecarSource = fileSource,
): Promise<CommandResponse> {
  const [installed, allRuns] = await Promise.all([listInstalledCommands(commandsDir), source.readCommandRuns(logDir)]);
  const spec = installed.find((c) => c.command === command);
  const own = allRuns
    .filter((r) => r.command === command)
    .sort((a, b) => (a.started ?? '').localeCompare(b.started ?? ''));
  if (!spec && own.length === 0) throw new Error(`command not found: ${command}`);

  // The current catalogue is the stable spine; fall back to the newest run's snapshot so
  // an uninstalled command still renders against the steps it actually ran under.
  const steps = spec?.steps ?? own[own.length - 1]?.steps ?? [];
  const filtered = filterRunsByFlags(own, flags);

  const markers: CommandHashMarker[] = [];
  let previous: string | null | undefined;
  for (const run of own) {
    const hash = run.commandHash ?? null;
    if (previous !== undefined && hash !== previous && run.started) {
      markers.push({ at: run.started, hash, previous });
    }
    previous = hash;
  }

  const profile = commandRunProfiles(filtered);

  return {
    command,
    installed: !!spec,
    steps,
    commandHash: spec?.commandHash ?? null,
    source: spec?.content ?? null,
    flags: [...new Set(own.flatMap((r) => r.flags ?? []))].sort(),
    appliedFlags: [...flags],
    runs: filtered.map(toListItem).reverse(), // newest first for the list; the scatter re-sorts
    agentTypes: summarizeAgentTypes(filtered),
    stepReach: stepReach(steps, filtered),
    patterns: patternFrequency(filtered),
    hashMarkers: markers,
    profile,
    meta: {
      totalRuns: own.length,
      filteredRuns: filtered.length,
      wallMeasuredRuns: profile.filter((s) => s.wallMeasured).length,
    },
  };
}

function toListItem(run: CommandRun): CommandRunListItem {
  const reached = (run.stepStats ?? []).filter((s) => s.step !== null && s.reached);
  return {
    runId: runKey(run),
    parentRunId: run.parentRunId ?? null,
    parentCommand: run.parentCommand ?? null,
    threadId: run.threadId,
    command: run.command,
    args: run.args ?? '',
    flags: run.flags ?? [],
    prompt: run.prompt ?? '',
    commandHash: run.commandHash ?? null,
    model: run.model ?? null,
    started: run.started ?? null,
    ended: run.ended ?? null,
    outcome: run.outcome ?? 'interrupted',
    interruption: run.interruption ?? null,
    reachedEnd: !!run.reachedEnd,
    totals: runTotals(run),
    patterns: [...new Set((run.patterns ?? []).map((p) => p.id))],
    lastStep: reached[reached.length - 1]?.step ?? null,
    meta: run.meta ?? { turnsUnmapped: 0, nodes: 0, attributed: 0, anchored: 0 },
  };
}

export interface CommandRunResponse {
  run: CommandRun;
  /** How often this run's patterns fire across the rest of the command's runs. */
  patterns: PatternFrequency[];
  /**
   * The existing per-session suggestions covering this run's window, as prose-level
   * diagnosis. Empty once the transcripts behind them have aged out — the run record
   * survives them, and this deliberately does not.
   */
  suggestions: SessionSuggestion[];
  meta: {
    /** Transcripts of this run's family still on disk — the graph can only draw these. */
    transcriptsPresent: number;
    transcripts: number;
    /** True when no captured request survives, so the delta inspector must say so. */
    requestsAgedOut: boolean;
  };
}

/**
 * One run's detail: the full record, its patterns' cross-run frequency, and the
 * suggestions engine's read on the sessions it spans. Throws a labelled error the
 * server maps to 404 when the store has no such run.
 */
export async function buildCommandRun(
  logDir: string,
  runId: string,
  source: SidecarSource = fileSource,
): Promise<CommandRunResponse> {
  const runs = await source.readCommandRuns(logDir);
  // By run id, so a nested run resolves rather than its host answering for it. A
  // top-level run's id *is* its thread id, so old links keep working.
  const run = runs.find((r) => runKey(r) === runId);
  if (!run) throw new Error(`command run not found: ${runId}`);

  const family = new Set(run.threadIds ?? [run.threadId]);
  const sessions = await source.listSessionGraphs(logDir);
  const present = sessions.filter((s) => family.has(s.threadId));
  const buckets = present.length === 0 ? [] : sessionSuggestionBuckets(sessions);

  return {
    run,
    patterns: patternFrequency(runs.filter((r) => r.command === run.command)),
    suggestions: buckets.filter((b) => b.threadIds.some((id) => family.has(id))).flatMap((b) => b.suggestions),
    meta: {
      transcriptsPresent: present.length,
      transcripts: family.size,
      requestsAgedOut: (run.turns ?? []).length === 0,
    },
  };
}

/** Which store answered a concepts read. */
export type ConceptStoreKind = 'remote' | 'local';

export interface ConceptStoreMeta {
  /**
   * The store the answer came from, named for the page to show: the hosted
   * store's read URL when it answered — never the token, and never anything
   * else the configured URL carried — or the local file's path **and the reason
   * it was read**, which is what stops an empty page reading as an empty corpus.
   */
  storePath: string;
  /** The same fact as a value rather than a label. */
  store: ConceptStoreKind;
  total: number;
}

export interface ConceptsResponse {
  /** Newest first — the order the page renders. */
  concepts: StoredConcept[];
  meta: ConceptStoreMeta;
}

/**
 * The concepts to serve, and the store they came from.
 *
 * The hosted store wins whenever it is configured, and a failure to read it
 * propagates rather than falling back — see `server/src/concepts-remote.ts`.
 * With no credentials the local file answers exactly as it did before.
 */
async function readConceptsFromStore(
  logDir: string,
  source: SidecarSource,
): Promise<{ concepts: StoredConcept[]; store: ConceptStoreKind; storePath: string }> {
  const remote = remoteConceptStore();
  if (remote) {
    return { concepts: await readRemoteConcepts(remote), store: 'remote', storePath: remoteConceptStoreLabel(remote) };
  }
  return {
    concepts: await source.readConcepts(logDir),
    store: 'local',
    storePath: `${conceptStorePath(logDir)} (local — CONCEPTS_URL/CONCEPTS_TOKEN unset, hosted store not read)`,
  };
}

/**
 * A concept as it is served, with the meta-skills dropped from both skill lists.
 *
 * The filter lives here rather than in the store reader or the ingester:
 * `logs/concepts.jsonl` keeps every word `/teach` wrote and the table stays a
 * faithful view of it, so only the served answer is trimmed. Both backings pass
 * through this, so shadow mode and the parity harness compare like with like.
 */
function toServedConcept(concept: StoredConcept): StoredConcept {
  const out: StoredConcept = { ...concept, skills: withoutMetaSkills(concept.skills) };
  // Absent stays absent: an empty list would claim the run surfaced nothing,
  // not that it never looked.
  if (concept.surfacedSkills) out.surfacedSkills = withoutMetaSkills(concept.surfacedSkills);
  return out;
}

/**
 * Everything `/teach` has recorded. The store is small and append-only, so the
 * whole list is returned rather than paged.
 */
export async function buildConcepts(logDir: string, source: SidecarSource = fileSource): Promise<ConceptsResponse> {
  const read = await readConceptsFromStore(logDir, source);
  const concepts = read.concepts.map(toServedConcept);
  return { concepts, meta: { storePath: read.storePath, store: read.store, total: concepts.length } };
}

export interface ConceptResponse {
  concept: StoredConcept;
  meta: ConceptStoreMeta;
}

/* --- Searching the corpus --- */

/**
 * A field of a record the query text was found in. Named per field because the
 * Concepts table renders `term`, `sentence`, `field` and `skills` and nothing else, so
 * *where* a hit matched is the difference between visible and unreachable text.
 */
export type ConceptSearchField =
  | 'term'
  | 'sentence'
  | 'field'
  | 'skills'
  | 'notes'
  | 'tips'
  | 'sources'
  | 'surfacedSkills';

/** Every field searched, in the order a match is reported and excerpted. */
const SEARCH_FIELDS: readonly ConceptSearchField[] = [
  'term',
  'sentence',
  'field',
  'skills',
  'notes',
  'tips',
  'sources',
  'surfacedSkills',
];

/**
 * The fields the Concepts table does not render. An excerpt is taken from these and
 * only these — quoting a `sentence` back at a reader looking at that column says nothing.
 */
const UNRENDERED_FIELDS: readonly ConceptSearchField[] = ['notes', 'tips', 'sources', 'surfacedSkills'];

/** Characters of context either side of a match in an excerpt. */
const EXCERPT_RADIUS = 90;

export interface ConceptSearchHit {
  /** The corpus record, exactly as `/api/concepts` serves it — `ord` included. */
  concept: StoredConcept;
  /** bm25 relevance from the hosted store, higher is better; `null` when unranked. */
  score: number | null;
  /** Which of the record's fields the query's words appear in. */
  matchedIn: ConceptSearchField[];
  /** A window of the matching prose, from a field the table never renders. */
  excerpt: string | null;
}

export interface ConceptSearchResponse {
  /** The query as it was searched — trimmed, and empty when there was none. */
  query: string;
  /**
   * Whether the order below is the hosted store's bm25 relevance. `false` means the
   * local file answered: still a search of the whole record, but in corpus order.
   */
  ranked: boolean;
  results: ConceptSearchHit[];
  meta: ConceptStoreMeta;
}

/** One field's text, flattened so a list searches as the words it holds. */
function conceptFieldText(concept: StoredConcept, field: ConceptSearchField): string {
  switch (field) {
    case 'term':
      return concept.term;
    case 'sentence':
      return concept.sentence;
    case 'field':
      return concept.field;
    case 'skills':
      return concept.skills.join(' ');
    case 'notes':
      return concept.notes ?? '';
    case 'tips':
      return (concept.tips ?? []).join('\n');
    case 'sources':
      return (concept.sources ?? []).join('\n');
    case 'surfacedSkills':
      return (concept.surfacedSkills ?? []).join(' ');
  }
}

/** The query's words, lowercased. Punctuation is matched literally. */
function searchTokens(query: string): string[] {
  return query.trim().toLowerCase().split(/\s+/).filter(Boolean);
}

/** A window of `text` around the first occurrence of `token`, elided at both ends. */
function excerptAround(text: string, token: string): string | null {
  const at = text.toLowerCase().indexOf(token);
  if (at < 0) return null;
  const start = Math.max(0, at - EXCERPT_RADIUS);
  const end = Math.min(text.length, at + token.length + EXCERPT_RADIUS);
  const body = text.slice(start, end).replace(/\s+/g, ' ').trim();
  if (!body) return null;
  return `${start > 0 ? '…' : ''}${body}${end < text.length ? '…' : ''}`;
}

/** Where a query's words landed in one record, and the prose to show for it. */
interface ConceptMatch {
  matchedIn: ConceptSearchField[];
  excerpt: string | null;
}

/**
 * Where a query's words land in one record, and the prose to show for it. A description
 * of a hit, never the ranking — the store's bm25 index tokenizes text this scan does
 * not, so a genuine hit can come back with an empty `matchedIn`.
 *
 * The reach is fuzzy, matching the scan that selected the record: a field answering
 * `imcremental` is where that word landed, and saying otherwise would report a hit as
 * matching nowhere.
 */
function describeMatch(concept: StoredConcept, tokens: string[]): ConceptMatch {
  const matchedIn = SEARCH_FIELDS.filter((field) => {
    const text = conceptFieldText(concept, field);
    return text !== '' && tokens.some((token) => fuzzyMatches(text, token));
  });

  for (const field of UNRENDERED_FIELDS) {
    if (!matchedIn.includes(field)) continue;
    const text = conceptFieldText(concept, field);
    for (const token of tokens) {
      const excerpt = excerptAround(text, token);
      if (excerpt) return { matchedIn, excerpt };
    }
  }
  return { matchedIn, excerpt: null };
}

/**
 * The corpus a query reaches fuzzily, best first.
 *
 * Every token must be answered by some field — the same conjunction the store's FTS
 * query applies to bare tokens — but a token is answered by a prefix, an infix or a
 * near-miss rather than by an exact substring. A record's score is the sum over tokens
 * of its best-answering field, so a term matched in two fields outranks one matched in
 * either alone.
 */
function fuzzyConceptMatches(concepts: StoredConcept[], tokens: string[]): { concept: StoredConcept; score: number }[] {
  const scored: { concept: StoredConcept; score: number }[] = [];
  for (const concept of concepts) {
    const texts = SEARCH_FIELDS.map((field) => conceptFieldText(concept, field)).filter((text) => text !== '');
    let total = 0;
    let answered = true;
    for (const token of tokens) {
      const best = fuzzyScoreBest(texts, token);
      if (best === null) {
        answered = false;
        break;
      }
      total += best;
    }
    if (answered) scored.push({ concept, score: total });
  }
  scored.sort((a, b) => b.score - a.score);
  return scored;
}

/** A record's identity across the export and the store's search: term plus timestamp. */
function conceptKey(term: string, savedAt: string): string {
  return `${term.trim().toLowerCase().replace(/\s+/g, ' ')} ${savedAt}`;
}

/**
 * The corpus in the hosted store's ranked order, joined on term-and-timestamp because a
 * hit carries no `ord` and `ord` is what the page addresses a row by. A hit matching no
 * corpus record is dropped — it would be a row with no permalink.
 */
function inRankedOrder(concepts: StoredConcept[], hits: RemoteConceptHitLike[]): StoredConcept[] {
  const byKey = new Map<string, StoredConcept[]>();
  for (const concept of concepts) {
    const key = conceptKey(concept.term, concept.savedAt);
    const bucket = byKey.get(key);
    if (bucket) bucket.push(concept);
    else byKey.set(key, [concept]);
  }
  const ordered: StoredConcept[] = [];
  for (const hit of hits) {
    // Shift rather than peek: two records genuinely identical on both halves of
    // the key are still two rows, and each hit should claim its own.
    const concept = byKey.get(conceptKey(hit.term, hit.savedAt))?.shift();
    if (concept) ordered.push(concept);
  }
  return ordered;
}

/** The shape {@link inRankedOrder} needs of a hit — see `concepts-remote.ts`. */
interface RemoteConceptHitLike {
  term: string;
  savedAt: string;
  score: number;
}

/**
 * The corpus searched by its prose. With the hosted store configured this proxies the
 * store's own bm25 route and rejoins its ranking to the corpus the page renders; with
 * the local file there is no index, so it is a substring scan over the *same* fields
 * and `ranked: false` says so.
 *
 * An empty query is neither an error nor a match-nothing: it answers no results,
 * leaving the caller to show the corpus unranked.
 */
export async function buildConceptSearch(
  logDir: string,
  query: string,
  source: SidecarSource = fileSource,
): Promise<ConceptSearchResponse> {
  const read = await readConceptsFromStore(logDir, source);
  const concepts = read.concepts.map(toServedConcept);
  const meta: ConceptStoreMeta = { storePath: read.storePath, store: read.store, total: concepts.length };
  const ranked = read.store === 'remote';

  const tokens = searchTokens(query);
  if (tokens.length === 0) return { query: '', ranked, results: [], meta };
  const trimmed = query.trim();

  const remote = remoteConceptStore();
  let matched: { concept: StoredConcept; score: number | null }[];
  if (ranked && remote) {
    const hits = await searchRemoteConcepts(remote, trimmed);
    const scoreByKey = new Map(hits.map((hit) => [conceptKey(hit.term, hit.savedAt), hit.score]));
    matched = inRankedOrder(concepts, hits).map((concept) => ({
      concept,
      score: scoreByKey.get(conceptKey(concept.term, concept.savedAt)) ?? null,
    }));
    // The store's index matches whole tokens, so a fragment or a typo comes back
    // empty from it while the corpus plainly holds the term — which is how
    // `inc` and `imcremental` both failed to find "Incremental Delivery". The
    // fuzzy scan widens that, **after** the ranked hits and never in place of
    // them: bm25 reaches prose this scan reads too, and it ranks it better.
    const alreadyRanked = new Set(matched.map((hit) => hit.concept));
    for (const { concept } of fuzzyConceptMatches(concepts, tokens)) {
      if (!alreadyRanked.has(concept)) matched.push({ concept, score: null });
    }
  } else {
    // No index to widen — the scan is the whole search, and the same conjunction
    // over the same fields the store's FTS query applies to bare tokens.
    matched = fuzzyConceptMatches(concepts, tokens).map(({ concept }) => ({ concept, score: null }));
  }

  // A reader typing a fragment is naming the **term**, not the prose around it,
  // and a relevance ranking computed over the whole record cannot tell those
  // apart: the store put "incremental delivery" nineteenth for `in`, behind
  // every record whose notes merely use the word. So a record whose term
  // answers at the start of something leads, best-answered first, and
  // everything else keeps the order it already had.
  const leading: { entry: (typeof matched)[number]; lead: number }[] = [];
  const trailing: typeof matched = [];
  for (const entry of matched) {
    const lead = fuzzyAnchoredScoreAll(entry.concept.term, tokens);
    if (lead === null) trailing.push(entry);
    else leading.push({ entry, lead });
  }
  if (leading.length > 0) {
    leading.sort((a, b) => b.lead - a.lead);
    matched = [...leading.map((hit) => hit.entry), ...trailing];
  }

  return {
    query: trimmed,
    ranked,
    results: matched.map(({ concept, score }) => ({ concept, score, ...describeMatch(concept, tokens) })),
    meta,
  };
}

/**
 * One concept, addressed by the line it sits on. Throws a labelled error the
 * server maps to 404 when the store has no such line.
 */
export async function buildConcept(
  logDir: string,
  ord: number,
  source: SidecarSource = fileSource,
): Promise<ConceptResponse> {
  const read = await readConceptsFromStore(logDir, source);
  const concept = read.concepts.find((c) => c.ord === ord);
  if (!concept) throw new Error(`concept not found: ${ord}`);
  return {
    concept: toServedConcept(concept),
    meta: { storePath: read.storePath, store: read.store, total: read.concepts.length },
  };
}

/**
 * What one recorded call turned out to be, decided here so the page never has to
 * read a JSON column to find out.
 *
 * The distinction this exists to draw: Jev's client is built never to throw, so
 * every failure comes back as an empty answer map and reaches the caller looking
 * like a result. `failed` is the call that never produced answers at all — a 401,
 * a 422, or a transport error that never got a status — and `partial` is the
 * quieter one, where answers came back but fewer than were asked for.
 */
export type JevCallOutcome = 'ok' | 'partial' | 'empty' | 'failed';

/** Which rows a read asks for. `all` is every row; the other two are the ones worth reading. */
export type JevCallFilter = 'all' | 'unanswered' | 'failed';

/** Whether a string off the query string names a filter. */
export function isJevCallFilter(value: string): value is JevCallFilter {
  return value === 'all' || value === 'unanswered' || value === 'failed';
}

/** One recorded exchange, as the table renders it. */
export interface JevCallRow {
  session: string;
  id: number;
  startedAt: string;
  endedAt: string | null;
  durationMs: number | null;
  endpoint: string | null;
  model: string | null;
  questionCount: number;
  answerCount: number;
  /**
   * How many questions came back with no answer. Derived from the two counts rather
   * than from `unanswered_ids`, because the counts are `NOT NULL` and the id list is
   * a JSON column — and sparing a reader that column is the point of this page.
   */
  unansweredCount: number;
  /** Null means no HTTP response arrived at all; {@link JevCallRow.errorName} says what did. */
  status: number | null;
  ok: boolean;
  requestBytes: number;
  responseBytes: number;
  /** Null, never 0: the response reported no usage, which is an unknown cost rather than a free one. */
  usageInputTokens: number | null;
  usageOutputTokens: number | null;
  errorName: string | null;
  errorMessage: string | null;
  outcome: JevCallOutcome;
}

/** One recording-proxy run, for the rows that name it. */
export interface JevSessionRow {
  session: string;
  startedAt: string;
  /** Null when the proxy was killed rather than stopped cleanly. */
  endedAt: string | null;
  endpoint: string;
  url: string | null;
  health: string | null;
  /** The run's own count of what it recorded; present on a clean stop only. */
  recorded: number | null;
}

/** How the whole table breaks down, counted before any filter or limit narrows it. */
export interface JevCallCounts {
  total: number;
  ok: number;
  partial: number;
  empty: number;
  failed: number;
  /** Questions asked across every row that got no answer back. */
  unansweredQuestions: number;
}

export interface JevCallsResponse {
  /** Newest first. */
  calls: JevCallRow[];
  /** The runs the returned calls belong to. */
  sessions: JevSessionRow[];
  meta: {
    counts: JevCallCounts;
    filter: JevCallFilter;
    limit: number;
    /** Rows matching the filter, which may exceed the number returned. */
    matched: number;
    returned: number;
    /**
     * False when there is no substrate to read — no database file, or one whose
     * schema step has not reached these tables. A machine that has never run the
     * recording proxy is the normal case, and it is an empty page rather than an error.
     */
    substrate: boolean;
  };
}

/** Rows returned when no `?limit=` says otherwise. */
const JEV_CALLS_DEFAULT_LIMIT = 200;

/** The most any one read will return, however large a `?limit=` asks for. */
const JEV_CALLS_MAX_LIMIT = 1000;

/**
 * The row shapes the selects below answer with. Every column is named explicitly.
 *
 * Both extend `Record<string, SQLOutputValue>`, the type `all()` returns: that makes
 * each row type a narrowing of what SQLite hands back, so one direct assertion states
 * it rather than a chain through `unknown`.
 */
interface JevCallDbRow extends Record<string, SQLOutputValue> {
  session: string;
  id: number;
  started_at: string;
  ended_at: string | null;
  duration_ms: number | null;
  endpoint: string | null;
  model: string | null;
  question_count: number;
  answer_count: number;
  status: number | null;
  ok: number;
  request_bytes: number;
  response_bytes: number;
  usage_input_tokens: number | null;
  usage_output_tokens: number | null;
  error_name: string | null;
  error_message: string | null;
}

interface JevSessionDbRow extends Record<string, SQLOutputValue> {
  session: string;
  started_at: string;
  ended_at: string | null;
  endpoint: string;
  url: string | null;
  health: string | null;
  recorded: number | null;
}

/**
 * What a recorded call amounts to.
 *
 * `ok` is the record's own reading of the response, so anything it did not call ok
 * is `failed` whether or not a status ever arrived. Past that, the counts decide:
 * nothing asked is nothing missing, no answers at all is `empty`, and fewer answers
 * than questions is `partial`.
 */
function jevOutcome(questionCount: number, answerCount: number, ok: boolean): JevCallOutcome {
  if (!ok) return 'failed';
  if (questionCount === 0) return 'ok';
  if (answerCount === 0) return 'empty';
  return answerCount < questionCount ? 'partial' : 'ok';
}

function toJevCallRow(row: JevCallDbRow): JevCallRow {
  const ok = row.ok === 1;
  return {
    session: row.session,
    id: row.id,
    startedAt: row.started_at,
    endedAt: row.ended_at,
    durationMs: row.duration_ms,
    endpoint: row.endpoint,
    model: row.model,
    questionCount: row.question_count,
    answerCount: row.answer_count,
    unansweredCount: Math.max(0, row.question_count - row.answer_count),
    status: row.status,
    ok,
    requestBytes: row.request_bytes,
    responseBytes: row.response_bytes,
    usageInputTokens: row.usage_input_tokens,
    usageOutputTokens: row.usage_output_tokens,
    errorName: row.error_name,
    errorMessage: row.error_message,
    outcome: jevOutcome(row.question_count, row.answer_count, ok),
  };
}

function emptyJevCalls(filter: JevCallFilter, limit: number, substrate: boolean): JevCallsResponse {
  return {
    calls: [],
    sessions: [],
    meta: {
      counts: { total: 0, ok: 0, partial: 0, empty: 0, failed: 0, unansweredQuestions: 0 },
      filter,
      limit,
      matched: 0,
      returned: 0,
      substrate,
    },
  };
}

/** `?limit=` as a row count, clamped; anything unreadable falls back to the default. */
function jevLimit(raw: string | null | undefined): number {
  const parsed = Number(raw);
  if (!Number.isFinite(parsed) || parsed <= 0) return JEV_CALLS_DEFAULT_LIMIT;
  return Math.min(Math.floor(parsed), JEV_CALLS_MAX_LIMIT);
}

export interface JevCallsOptions {
  filter?: JevCallFilter;
  /** The raw `?limit=`; parsed and clamped here rather than by the caller. */
  limit?: string | null;
}

/**
 * The recorded Jev traffic, newest first.
 *
 * **Read-only, and it never migrates.** The rows are written by `db/ingest-jev.ts`
 * from a keep a recording proxy in the sibling `my-command` repository owns; nothing
 * here asks Jev anything. The handle is opened read-only and closed again per call,
 * so this holds no state between requests and cannot change what it is looking at.
 *
 * **Having nothing to read is the normal state, not an error.** A machine that has
 * never run the recording proxy has no database file, and one whose schema step has
 * not reached `jev_call` has no such table — both answer with an empty payload and
 * `meta.substrate: false`, which is what lets the page draw an empty state rather
 * than a failure.
 *
 * The counts in `meta` are taken over the whole table, before the filter and the
 * limit narrow it, so the page can say how much it is not showing.
 */
export function buildJevCalls(logDir: string, opts: JevCallsOptions = {}): JevCallsResponse {
  const filter: JevCallFilter = opts.filter ?? 'all';
  const limit = jevLimit(opts.limit);

  let db: DatabaseSync;
  try {
    db = openDbReadOnly(logDir);
  } catch {
    // No database file at all — this machine has recorded nothing.
    return emptyJevCalls(filter, limit, false);
  }

  try {
    // A row is "short" when fewer answers came back than questions went out, and
    // "failed" when the record did not call the response ok. Both readings are the
    // page's whole question, so both are asked in SQL rather than after the fact.
    const short = 'answer_count < question_count';
    const failed = 'ok <> 1';
    const where = filter === 'failed' ? `WHERE ${failed}` : filter === 'unanswered' ? `WHERE ${short}` : '';

    // SAFETY: every column below is named in this select list and typed by
    // `JevCallDbRow`; `where` is composed from the two literals above and never from
    // input, and the limit is an integer clamped by `jevLimit`.
    const calls = (
      db
        .prepare(
          `SELECT session, id, started_at, ended_at, duration_ms, endpoint, model,
                  question_count, answer_count, status, ok, request_bytes, response_bytes,
                  usage_input_tokens, usage_output_tokens, error_name, error_message
             FROM jev_call
             ${where}
            ORDER BY started_at DESC, session DESC, id DESC
            LIMIT ?`,
        )
        .all(limit) as JevCallDbRow[]
    ).map(toJevCallRow);

    // SAFETY: each aggregate is aliased to the name the row type declares, and an
    // aggregate with no GROUP BY always answers exactly one row.
    const tally = db
      .prepare(
        `SELECT count(*) AS total,
                sum(CASE WHEN ${failed} THEN 1 ELSE 0 END) AS failed,
                sum(CASE WHEN ok = 1 AND question_count > 0 AND answer_count = 0 THEN 1 ELSE 0 END) AS empty,
                sum(CASE WHEN ok = 1 AND answer_count > 0 AND ${short} THEN 1 ELSE 0 END) AS partial,
                sum(CASE WHEN ${short} THEN question_count - answer_count ELSE 0 END) AS unanswered
           FROM jev_call`,
      )
      .get() as {
      total: number;
      failed: number | null;
      empty: number | null;
      partial: number | null;
      unanswered: number | null;
    };

    // SAFETY: `count(*)` aliased to `n` is the whole select list, so this is one row.
    const matched =
      where === '' ? tally.total : (db.prepare(`SELECT count(*) AS n FROM jev_call ${where}`).get() as { n: number }).n;

    const failedCount = tally.failed ?? 0;
    const emptyCount = tally.empty ?? 0;
    const partialCount = tally.partial ?? 0;

    // Only the runs the returned rows name, so a keep with hundreds of runs does not
    // ship every one of them to render a page showing twenty calls.
    const named = [...new Set(calls.map((call) => call.session))];
    const sessions: JevSessionRow[] =
      named.length === 0
        ? []
        : // SAFETY: every column is named in this select list and typed by
          // `JevSessionDbRow`; the placeholder run is built from the row count alone.
          (
            db
              .prepare(
                `SELECT session, started_at, ended_at, endpoint, url, health, recorded
                   FROM jev_session
                  WHERE session IN (${named.map(() => '?').join(', ')})`,
              )
              .all(...named) as JevSessionDbRow[]
          ).map((row) => ({
            session: row.session,
            startedAt: row.started_at,
            endedAt: row.ended_at,
            endpoint: row.endpoint,
            url: row.url,
            health: row.health,
            recorded: row.recorded,
          }));

    return {
      calls,
      sessions,
      meta: {
        counts: {
          total: tally.total,
          ok: tally.total - failedCount - emptyCount - partialCount,
          partial: partialCount,
          empty: emptyCount,
          failed: failedCount,
          unansweredQuestions: tally.unanswered ?? 0,
        },
        filter,
        limit,
        matched,
        returned: calls.length,
        substrate: true,
      },
    };
  } catch {
    // A database whose schema step has not reached these tables: no such table, which
    // every caller reads as "nothing recorded" rather than as a broken substrate.
    return emptyJevCalls(filter, limit, false);
  } finally {
    db.close();
  }
}
