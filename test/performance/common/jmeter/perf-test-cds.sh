#!/usr/bin/env bash
# Runs the CDS performance test scenarios with Apache JMeter.
#
# Each scenario runs one time for each load level. The samples in the warm-up
# period are not in the summary. The structure follows
# https://github.com/wso2/performance-is (common/jmeter/perf-test-is.sh).
#
# The test cases T1 to T8 are in planning/cds-test-cases-plan.md of the
# performance work. T5 to T8 need the seed profiles and the database snapshot
# that run-performance-tests.sh makes (-S there).

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
perf_dir="$(cd "$script_dir/../.." && pwd)"
tools="$perf_dir/common/tools"

# --------------------------------------------------------------------------- #
# Scenarios. One line for each scenario, with these fields:
#   name           a unique name. -i and -e select scenarios by a part of it.
#   display name
#   jmx file       relative to this directory. For the script mode: a command.
#   labels         the measured sample labels, separated by ";". A label of the
#                  form <label>@<column> uses that result column as the time.
#   mode           users: the levels are concurrent users (-c).
#                  rate: the levels are arrival rates in jobs for each second (-t).
#                  rate:<seconds>: the same, and one job takes up to <seconds> s, so the
#                  runner starts rate x <seconds> threads. "rate" alone is rate:0.2.
#                  script: run the command one time. No JMeter levels.
#   prepare        cds-admin.py commands before the scenario, separated by ";".
#                  "restore" restores the seed snapshot.
#   data           "incoming:<exact %>:<fuzzy %>": a new data file for each level
#                  (data-gen.py incoming). Empty: no data file.
#   levels         optional. The levels of this scenario, in place of -c or -t.
#                  -L sets other levels for one run.
# To add a scenario, add a line.
#
# The publication scenarios (see PUBLICATION-RUNS.md):
#   *_rate         T1 to T4 at fixed rates (open model). Give the rates of each
#                  deployment with -L, because the capacity is not the same.
#   t7_backlog_*   the matching backlog: a burst of jobs, then the time to an
#                  empty queue (the "drain" level).
#   s1_ to s4_     profile search. They restore the seed snapshot and use rule
#                  set E2F1, the base rule set. S2 needs its fuzzy full name rule.
#
# The rule sets (cds-admin.py RULE_SETS). The name gives the number of rules:
# E = exact (deterministic), F = fuzzy.
#   E1    email                 E2F1  email, phone + full name (the base, -u E2F1)
#   F1    full name             E2F2  email, phone + full name, address
#   E1F1  email + full name     E3F2  email, phone, NIC + full name, address (the seed)
# T5 has no rule set of its own: it uses the base rule set of -u. T7 runs each rule
# set (t7_unification_<rule set> at fixed rates, t7_backlog_<rule set> at "drain").
# --------------------------------------------------------------------------- #
scenarios=(
  "t1_anonymous_profile_creation|T1 Anonymous Profile Creation|profile/Anonymous_Visitor_Profile_Creation.jmx|1 Create Profile|users||"
  "t2_profile_update|T2 Profile Update|profile/Profile_Update.jmx|1 Update Profile|users||"
  "t3_registration_sync|T3 Registration Sync|sync/Registration_Sync.jmx|1 Registration Sync|users||"
  "t4_login_sync|T4 Login Sync|sync/Login_Sync.jmx|3 Login Sync;5 Time To Merge@mergeMs|users||"
  "t5_profile_link|T5 Profile Link (base rule set)|profile/Profile_Link.jmx|3 Link Profile|users|restore|incoming:0:0"
  "t7_unification_e1|T7 Unification E1 (1 exact)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E1|incoming:20:20"
  "t7_unification_f1|T7 Unification F1 (1 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset F1|incoming:20:20"
  "t7_unification_e1f1|T7 Unification E1F1 (1 exact, 1 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E1F1|incoming:20:20"
  "t7_unification_e2f1|T7 Unification E2F1 (2 exact, 1 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E2F1|incoming:20:20"
  "t7_unification_e2f2|T7 Unification E2F2 (2 exact, 2 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E2F2|incoming:20:20"
  "t7_unification_e3f2|T7 Unification E3F2 (3 exact, 2 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E3F2|incoming:20:20"
  "t8_rule_activation_reindex|T8 Rule Activation and Reindex|t8-reindex.sh||script|restore;ruleset E3F2|"
  "t1_anonymous_profile_creation_rate|T1 Anonymous Profile Creation (fixed rate)|profile/Anonymous_Visitor_Profile_Creation_Rate.jmx|1 Create Profile|rate:0.25|||400 800 1200"
  "t2_profile_update_rate|T2 Profile Update (fixed rate)|profile/Profile_Update_Rate.jmx|1 Update Profile|rate:0.25|||400 800 1200"
  "t3_registration_sync_rate|T3 Registration Sync (fixed rate)|sync/Registration_Sync_Rate.jmx|1 Registration Sync|rate:0.25|||400 800 1200"
  "t4_login_sync_rate|T4 Login Sync (fixed rate)|sync/Login_Sync_Rate.jmx|3 Login Sync;5 Time To Merge@mergeMs|rate:2|||50 100 200 300 500"
  "t7_backlog_e1|T7 Matching Backlog E1 (1 exact)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E1|incoming:20:20|drain"
  "t7_backlog_f1|T7 Matching Backlog F1 (1 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset F1|incoming:20:20|drain"
  "t7_backlog_e1f1|T7 Matching Backlog E1F1 (1 exact, 1 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E1F1|incoming:20:20|drain"
  "t7_backlog_e2f1|T7 Matching Backlog E2F1 (2 exact, 1 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E2F1|incoming:20:20|drain"
  "t7_backlog_e2f2|T7 Matching Backlog E2F2 (2 exact, 2 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E2F2|incoming:20:20|drain"
  "t7_backlog_e3f2|T7 Matching Backlog E3F2 (3 exact, 2 fuzzy)|unification/Unification_Load.jmx|1 Create Profile|rate|restore;ruleset E3F2|incoming:20:20|drain"
  "s1_search_exact_email|S1 Search by Email|search/Search_Exact_Email.jmx|1 Search Exact Email|users|restore;ruleset E2F1|incoming:100:0|10 50 100"
  "s2_search_fuzzy_name|S2 Search by Similar Name|search/Search_Fuzzy_Name.jmx|1 Search Fuzzy Name|users|restore;ruleset E2F1|incoming:0:100|10 50 100"
  "s3_search_contains_email|S3 Search by Part of Email|search/Search_Contains_Email.jmx|1 Search Contains Email|users|restore;ruleset E2F1|incoming:100:0|10 50 100"
  "s4_list_by_last_name|S4 List by Last Name|search/List_By_Last_Name.jmx|1 List By Last Name|users|restore;ruleset E2F1|incoming:100:0|10 50 100"
)

# --------------------------------------------------------------------------- #
# Defaults
# --------------------------------------------------------------------------- #
concurrent_users="50 100 150 300 500"
arrival_rates="50 100 250 500 1000 drain"
duration_minutes=15
warmup_minutes=5
ramp_up_seconds=""
cds_host="localhost"
cds_port=8900
is_host="localhost"
is_port=9443
org="carbon.super"
state_file=""
results_dir="$perf_dir/results"
include_scenarios=""
exclude_scenarios=""
jmeter_heap="2g"
seed_count="${SEED_COUNT:-100000}"
queue_wait_minutes=30
base_ruleset=""
drain_rate="${DRAIN_RATE:-2000}"
drain_seconds="${DRAIN_SECONDS:-30}"
level_overrides=()
fresh_start=""

usage() {
  cat <<EOF
Usage: $0 [options]

  -c <users>     Concurrent users for the users scenarios, in quotes. Default: "$concurrent_users".
  -t <rates>     Arrival rates (jobs for each second) for the rate scenarios, in
                 quotes. The value "drain" sends $drain_rate jobs for each second for
                 $drain_seconds s, then measures the time until the queue is empty.
                 Default: "$arrival_rates".
  -d <minutes>   Test duration for each level. Decimals are permitted. Default: $duration_minutes.
  -w <minutes>   Warm-up time, not in the summary. Decimals are permitted. Default: $warmup_minutes.
  -r <seconds>   Ramp-up time. Default: 10 % of the warm-up time, minimum 1.
  -H <host>      CDS host. Default: $cds_host.
  -P <port>      CDS port. Default: $cds_port.
  -I <host>      Identity server host. Default: $is_host.
  -Q <port>      Identity server port. Default: $is_port.
  -o <org>       Organization handle. Default: $org.
  -s <file>      File with CLIENT_ID and CLIENT_SECRET lines, for example the
                 state.env of scripts/local-setup/script.sh.
  -i <names>     Run only the scenarios whose name contains one of these texts,
                 separated by commas. For example: -i t1_,t2_,t3_
  -e <names>     Do not run the scenarios whose name contains one of these texts.
  -n <count>     The seed profile count, for the data of T5, T7, and S1 to S4. Default: $seed_count.
  -u <rule set>  The base rule set: the rule set of the scenarios that set no rule
                 set (T1 to T5), for example E2F1 (email, phone + full name). The
                 publication runs use -u E2F1. Default: the rules of the seed
                 snapshot (E3F2).
  -q <minutes>   After each level, wait at most this time for an empty unification
                 queue. Default: $queue_wait_minutes.
  -L <name>=<levels>
                 The levels of one scenario (the full name), in quotes. Give -L one
                 time for each scenario. For example:
                 -L "t1_anonymous_profile_creation_rate=400 800 1200"
                 Order of use: -L, then the levels of the scenario line, then -c or -t.
  -X <scope>     Start each test from the same state: restore the seed snapshot
                 (this also restarts CDS), then set the rule set of the scenario.
                 scenario: before each scenario. level: before each level.
                 Default: only the scenarios with "restore" restore the snapshot.
  -m <heap>      JMeter heap size. Default: $jmeter_heap.
  -R <dir>       Results directory. Default: $results_dir.
  -l             List the scenarios and exit.
  -h             Show this help and exit.

Credentials: set CLIENT_ID and CLIENT_SECRET in the environment, or use -s.
As an alternative, set CDS_TOKEN to an access token. Then the test does not call
the token endpoint. The sync scenarios (T3, T4) also need CDS_SYNC_USER and
CDS_SYNC_PASS in the environment or in the file of -s.

The queue statistics need QUEUE_CSV (the output of tools/queue-monitor.sh) in
the environment. run-performance-tests.sh sets it.
EOF
}

list_scenarios() {
  local entry name display
  for entry in "${scenarios[@]}"; do
    IFS='|' read -r name display _ <<<"$entry"
    printf '%-36s %s\n' "$name" "$display"
  done
}

while getopts "c:t:d:w:r:H:P:I:Q:o:s:i:e:n:q:u:m:R:L:X:lh" opt; do
  case "$opt" in
    c) concurrent_users="$OPTARG" ;;
    t) arrival_rates="$OPTARG" ;;
    d) duration_minutes="$OPTARG" ;;
    w) warmup_minutes="$OPTARG" ;;
    r) ramp_up_seconds="$OPTARG" ;;
    H) cds_host="$OPTARG" ;;
    P) cds_port="$OPTARG" ;;
    I) is_host="$OPTARG" ;;
    Q) is_port="$OPTARG" ;;
    o) org="$OPTARG" ;;
    s) state_file="$OPTARG" ;;
    i) include_scenarios="$OPTARG" ;;
    e) exclude_scenarios="$OPTARG" ;;
    n) seed_count="$OPTARG" ;;
    q) queue_wait_minutes="$OPTARG" ;;
    u) base_ruleset="$OPTARG" ;;
    m) jmeter_heap="$OPTARG" ;;
    R) results_dir="$OPTARG" ;;
    L) level_overrides+=("$OPTARG") ;;
    X) fresh_start="$OPTARG" ;;
    l) list_scenarios; exit 0 ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

case "$fresh_start" in
  ""|scenario|level) ;;
  *) echo "-X must be scenario or level." >&2; exit 2 ;;
esac

command -v jmeter >/dev/null 2>&1 || { echo "jmeter is not installed or not in PATH." >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "python3 is not installed or not in PATH." >&2; exit 1; }

# Reads one KEY=value line from the state file. The value is not printed.
state_get() {
  local key="$1" line
  line="$(grep -E "^(export )?${key}=" "$state_file" | tail -n 1 || true)"
  line="${line#export }"
  line="${line#*=}"
  line="${line%\"}"; line="${line#\"}"
  line="${line%\'}"; line="${line#\'}"
  printf '%s' "$line"
}

if [ -n "$state_file" ]; then
  [ -r "$state_file" ] || { echo "Cannot read the state file: $state_file" >&2; exit 1; }
  CLIENT_ID="${CLIENT_ID:-$(state_get CLIENT_ID)}"
  CLIENT_SECRET="${CLIENT_SECRET:-$(state_get CLIENT_SECRET)}"
  CDS_SYNC_USER="${CDS_SYNC_USER:-$(state_get CDS_SYNC_USER)}"
  CDS_SYNC_PASS="${CDS_SYNC_PASS:-$(state_get CDS_SYNC_PASS)}"
fi

if [ -z "${CDS_TOKEN:-}" ] && { [ -z "${CLIENT_ID:-}" ] || [ -z "${CLIENT_SECRET:-}" ]; }; then
  echo "No credentials. Set CLIENT_ID and CLIENT_SECRET, or use -s <state file>, or set CDS_TOKEN." >&2
  exit 1
fi

to_seconds() { awk -v m="$1" 'BEGIN { printf "%d", m * 60 }'; }
duration_seconds="$(to_seconds "$duration_minutes")"
warmup_seconds="$(to_seconds "$warmup_minutes")"
if [ "$duration_seconds" -le "$warmup_seconds" ]; then
  echo "The test duration must be longer than the warm-up time." >&2
  exit 1
fi
if [ -z "$ramp_up_seconds" ]; then
  ramp_up_seconds=$(( warmup_seconds / 10 ))
  [ "$ramp_up_seconds" -ge 1 ] || ramp_up_seconds=1
fi

# The secrets go to JMeter in a properties file, not on the command line, so
# that they do not show in the process list.
secrets_file="$(mktemp)"
chmod 600 "$secrets_file"
data_file=""
trap 'rm -f "$secrets_file" ${data_file:+"$data_file"}' EXIT
{
  [ -n "${CLIENT_ID:-}" ] && printf 'clientId=%s\n' "$CLIENT_ID"
  [ -n "${CLIENT_SECRET:-}" ] && printf 'clientSecret=%s\n' "$CLIENT_SECRET"
  [ -n "${CDS_TOKEN:-}" ] && printf 'token=%s\n' "$CDS_TOKEN"
  [ -n "${CDS_SYNC_USER:-}" ] && printf 'syncUser=%s\n' "$CDS_SYNC_USER"
  [ -n "${CDS_SYNC_PASS:-}" ] && printf 'syncPass=%s\n' "$CDS_SYNC_PASS"
  true
} >"$secrets_file"

mkdir -p "$results_dir"
summary_file="$results_dir/summary.csv"
queue_file="$results_dir/queue-summary.csv"
counts_file="$results_dir/unification-counts.jsonl"
printf 'scenario,level,label,%s\n' "$(python3 "$tools/summarize.py" --header)" >"$summary_file"
printf 'scenario,level,%s\n' "$(python3 "$tools/queue-stats.py" --header)" >"$queue_file"
# The database work of each level (pg_stat_statements before and after the level, with the
# queue drain). The file stays empty if the runner has no access to the CDS database.
db_file="$results_dir/db-by-level.csv"
printf 'scenario,level,%s\n' "$(python3 "$tools/pg-stats-diff.py" --header)" >"$db_file"
# The same for the IS database server (all IS databases). IS introspects each token that CDS
# gets, so the IS database also does work for each CDS request. The file stays empty if the
# runner has no access to the IS database (IS_DB_HOST).
is_db_file="$results_dir/is-db-by-level.csv"
printf 'scenario,level,%s\n' "$(python3 "$tools/pg-stats-diff.py" --header)" >"$is_db_file"
: >"$counts_file"
# The disk of the CDS nodes after each scenario (the CDS log grows with the requests).
disk_file="$results_dir/disk-usage.csv"
python3 "$tools/cds-admin.py" disk --header >"$disk_file" 2>/dev/null || : >"$disk_file"

export HEAP="-Xms${jmeter_heap} -Xmx${jmeter_heap}"

# matches LIST NAME - true if NAME contains one of the comma-separated texts.
matches() {
  local item
  local IFS=','
  for item in $1; do
    [ -n "$item" ] && [[ "$2" == *"$item"* ]] && return 0
  done
  return 1
}

# wait_for_queue - waits until the unification queue is empty, at most
# queue_wait_minutes. Returns 1 on a time-out.
wait_for_queue() {
  [ -n "${QUEUE_CSV:-}" ] || return 0
  local limit=$(( $(date +%s) + queue_wait_minutes * 60 )) size
  sleep 15
  while [ "$(date +%s)" -lt "$limit" ]; do
    size="$(tail -n 1 "$QUEUE_CSV" | cut -d, -f2)"
    [ "$size" = "0" ] && return 0
    sleep 10
  done
  return 1
}

# JMeter closes the connections of a thread at the start of each iteration by
# default. The callers of CDS are applications that keep their connections, and
# a new TLS connection for each request uses all the client ports of the load
# generator. Thus the runs below keep the connections open.

# The active rule set. The seed snapshot has rule set E3F2, and a "restore" step goes back to it.
active_ruleset=E3F2

# run_prepare STEPS - runs the cds-admin.py steps (separated by ";"). Returns 1 if a step fails.
run_prepare() {
  local steps step
  [ -n "$1" ] || return 0
  IFS=';' read -r -a steps <<<"$1"
  for step in "${steps[@]}"; do
    if [ "$step" = "restore" ]; then
      python3 "$tools/cds-admin.py" restore "${SNAPSHOT:?Set SNAPSHOT to the seed snapshot}" || return 1
      active_ruleset=E3F2
    else
      # shellcheck disable=SC2086  # The step has a command and its arguments.
      python3 "$tools/cds-admin.py" $step || return 1
      if [[ "$step" == ruleset* ]]; then active_ruleset="${step#ruleset }"; fi
    fi
  done
  # The rules cache of CDS keeps a value for 30 seconds. A restore restarts CDS, so a
  # restore alone needs no wait.
  [ "$1" = "restore" ] || sleep 35
}

# levels_of NAME DEFAULT - the levels of a scenario: -L, else DEFAULT.
levels_of() {
  local item
  for item in ${level_overrides[@]+"${level_overrides[@]}"}; do
    if [ "${item%%=*}" = "$1" ]; then printf '%s' "${item#*=}"; return; fi
  done
  printf '%s' "$2"
}

failed=0
for entry in "${scenarios[@]}"; do
  IFS='|' read -r name display jmx labels mode prepare data scenario_levels <<<"$entry"

  if [ -n "$include_scenarios" ] && ! matches "$include_scenarios" "$name"; then continue; fi
  if [ -n "$exclude_scenarios" ] && matches "$exclude_scenarios" "$name"; then continue; fi

  echo "## $display"
  # Each scenario starts with an empty unification queue (see cmd_purge_queue).
  python3 "$tools/cds-admin.py" purge-queue || true
  # -X: each test starts from the seed snapshot (rule set E3F2).
  if [ -n "$fresh_start" ] && [[ "$prepare" != restore* ]]; then
    prepare="restore${prepare:+;$prepare}"
  fi
  # -u: a scenario that sets no rule set runs with the base rule set. After a restore,
  # the rule set is E3F2 again, so the scenario sets the base rule set again. With
  # -X level, run_prepare runs these steps before each level (restore, then the base).
  if [ -n "${base_ruleset:-}" ] && [[ "$prepare" != *ruleset* ]] &&
    { [ "$active_ruleset" != "$base_ruleset" ] || [[ "$prepare" == restore* ]]; }; then
    prepare="${prepare:+$prepare;}ruleset $base_ruleset"
  fi
  if [ "$fresh_start" != "level" ] || [ "$mode" = "script" ]; then
    run_prepare "$prepare" || { failed=1; continue; }
  fi

  if [ "$mode" = "script" ]; then
    run_dir="$results_dir/$name"
    mkdir -p "$run_dir"
    if ! "$tools/$jmx" -R "$run_dir" -q "$secrets_file" -H "$cds_host" -P "$cds_port" \
        -I "$is_host" -Q "$is_port" -o "$org" >"$run_dir/run.out" 2>&1; then
      echo "  The script failed. See $run_dir/run.out" >&2
      failed=1
    fi
    cat "$run_dir/run.out"
    continue
  fi

  if [[ "$mode" == rate* ]]; then levels="$arrival_rates"; else levels="$concurrent_users"; fi
  levels="$(levels_of "$name" "${scenario_levels:-$levels}")"
  # rate:<seconds>: the time of one job, for the thread count. The default is 0.2 s.
  job_seconds=0.2
  [[ "$mode" == rate:* ]] && job_seconds="${mode#rate:}"
  level_index=0
  for level in $levels; do
    level_index=$((level_index + 1))
    if [ "$fresh_start" = "level" ]; then
      run_prepare "$prepare" || { failed=1; continue; }
    fi
    run_dir="$results_dir/$name/$level"
    rm -rf "$run_dir"
    mkdir -p "$run_dir"
    time_s="$duration_seconds" warm_s="$warmup_seconds" ramp_s="$ramp_up_seconds"
    load_args=()
    if [[ "$mode" == rate* ]]; then
      rate="$level"
      if [ "$level" = "drain" ]; then
        rate="$drain_rate" time_s="$drain_seconds" warm_s=0 ramp_s=1
      fi
      # Enough threads for the rate when a job takes up to job_seconds. If the jobs take
      # longer, the threads are all busy, and the measured throughput is less than the rate.
      threads="$(awk -v r="$rate" -v j="$job_seconds" 'BEGIN { printf "%d", r * j + 0.5 }')"
      [ "$threads" -ge 20 ] || threads=20
      [ "$threads" -le 2000 ] || threads=2000
      load_args=(-Jrate="$rate" -Jconcurrency="$threads")
      echo "# $display: $level jobs/s, $time_s s (warm-up $warm_s s)"
    else
      load_args=(-Jconcurrency="$level")
      echo "# $display: $level users, $time_s s (warm-up $warm_s s)"
    fi

    data_args=()
    if [ -n "$data" ]; then
      IFS=':' read -r _ exact_pct fuzzy_pct <<<"$data"
      rows=$(( ${rate:-100} * time_s + 10000 ))
      # A users level makes at most about 20 iterations for each user and second.
      # The data set starts again at the end of the file (recycle), so 2 million
      # rows are enough.
      [ "$mode" = "users" ] && rows=$(( level * time_s * 20 + 10000 ))
      [ "$rows" -le 2000000 ] || rows=2000000
      data_file="$results_dir/.data-$name-$level.csv"
      # Each level gets new values (a new offset), so that a level does not
      # match the profiles of the level before it.
      python3 "$tools/data-gen.py" incoming "$seed_count" $(( level_index * 10000000 )) "$rows" \
        "$data_file" "$exact_pct" "$fuzzy_pct"
      data_args=(-JdataFile="$data_file")
    fi
    # The link test links each profile to a new user, and CDS reads that user from IS.
    # Each level gets its own users. At 10 users a level makes about 20 links for each
    # user and second, so the pool has 25 for each user and second. At more users the
    # IS lookup limits the rate (about 500 links/s on Two Node), so the pool stops at
    # 1,000 links/s. A larger pool only adds setup time and fills the IS user tables.
    if [[ "$jmx" == */Profile_Link.jmx ]]; then
      link_prefix="link-L$level-"
      link_rate=$(( level * 25 < 1000 ? level * 25 : 1000 ))
      python3 "$tools/cds-admin.py" is-users "$link_prefix" 1 $(( link_rate * time_s + 10000 )) \
        || { failed=1; continue; }
      data_args+=(-JlinkPrefix="$link_prefix")
    fi

    python3 "$tools/cds-admin.py" pg-stats "$run_dir/.pg-stats-before.csv" >/dev/null 2>&1 \
      || rm -f "$run_dir/.pg-stats-before.csv"
    python3 "$tools/cds-admin.py" pg-stats-is "$run_dir/.is-pg-stats-before.csv" >/dev/null 2>&1 \
      || rm -f "$run_dir/.is-pg-stats-before.csv"
    level_start="$(date +%s)"
    if ! jmeter -n -t "$script_dir/$jmx" \
      -q "$secrets_file" \
      -Jhost="$cds_host" -Jport="$cds_port" \
      -JisHost="$is_host" -JisPort="$is_port" \
      -Jorg="$org" \
      "${load_args[@]}" ${data_args[@]+"${data_args[@]}"} \
      -JrampUpPeriod="$ramp_s" -Jtime="$time_s" \
      -Jjmeter.save.saveservice.output_format=csv \
      -Jsample_variables=mergeMs \
      -Jhttpclient.reset_state_on_thread_group_iteration=false \
      -l "$run_dir/results.jtl" -j "$run_dir/jmeter.log" >"$run_dir/jmeter.out" 2>&1; then
      echo "  JMeter failed. See $run_dir/jmeter.out" >&2
      failed=1
      continue
    fi
    level_end="$(date +%s)"

    IFS=';' read -r -a label_list <<<"$labels"
    for label in "${label_list[@]}"; do
      if line="$(python3 "$tools/summarize.py" "$run_dir/results.jtl" "$label" "$warm_s")"; then
        printf '%s,%s,"%s",%s\n' "$name" "$level" "${label%@*}" "$line" >>"$summary_file"
        echo "  ${label%@*}: $line"
      else
        echo "  No summary for $label. See $run_dir/jmeter.log" >&2
        failed=1
      fi
    done

    # Many scenarios send unification jobs (T3 to T7). A backlog from one level
    # must not slow the next level or the next scenario, so wait for an empty
    # queue after each level.
    if [ -n "${QUEUE_CSV:-}" ]; then
      if ! wait_for_queue; then
        echo "  The queue is not empty after $queue_wait_minutes minutes." >&2
      fi
      if q="$(python3 "$tools/queue-stats.py" "$QUEUE_CSV" "$level_start" "$level_end" "$warm_s")"; then
        printf '%s,%s,%s\n' "$name" "$level" "$q" >>"$queue_file"
        echo "  queue: $q"
      fi
    fi
    if [ -n "$data" ]; then
      python3 "$tools/cds-admin.py" counts "$level_start" "$(date +%s)" \
        | sed "s/^{/{\"scenario\": \"$name\", \"level\": \"$level\", /" >>"$counts_file" || true
      tail -n 1 "$counts_file" | sed 's/^/  counts: /'
    fi
    if [ -s "$run_dir/.pg-stats-before.csv" ] &&
      python3 "$tools/cds-admin.py" pg-stats "$run_dir/.pg-stats-after.csv" >/dev/null 2>&1 &&
      d="$(python3 "$tools/pg-stats-diff.py" "$run_dir/.pg-stats-before.csv" \
        "$run_dir/.pg-stats-after.csv" "$run_dir/pg-stat-statements.csv")"; then
      printf '%s,%s,%s\n' "$name" "$level" "$d" >>"$db_file"
      echo "  database: $d"
    fi
    rm -f "$run_dir/.pg-stats-before.csv" "$run_dir/.pg-stats-after.csv"
    if [ -s "$run_dir/.is-pg-stats-before.csv" ] &&
      python3 "$tools/cds-admin.py" pg-stats-is "$run_dir/.is-pg-stats-after.csv" >/dev/null 2>&1 &&
      d="$(python3 "$tools/pg-stats-diff.py" "$run_dir/.is-pg-stats-before.csv" \
        "$run_dir/.is-pg-stats-after.csv" "$run_dir/is-pg-stat-statements.csv")"; then
      printf '%s,%s,%s\n' "$name" "$level" "$d" >>"$is_db_file"
      echo "  IS database: $d"
    fi
    rm -f "$run_dir/.is-pg-stats-before.csv" "$run_dir/.is-pg-stats-after.csv"
    [ -z "$data_file" ] || rm -f "$data_file"
    data_file=""
  done
  python3 "$tools/cds-admin.py" disk "$name" >>"$disk_file" 2>/dev/null || true
done

echo
echo "Summary: $summary_file"
column -s, -t "$summary_file" 2>/dev/null || cat "$summary_file"
exit "$failed"
