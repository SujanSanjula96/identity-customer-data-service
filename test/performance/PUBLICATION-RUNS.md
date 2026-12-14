# CDS 1.0.0 publication runs

This file gives the runs for the public performance results of CDS 1.0.0. There are four
parts:

1. A pilot: one day with two stacks. The pilot settles the open questions. Its numbers are
   internal only. Do not publish them.
2. Two informational runs (C and D) for the risks that the pilot found. Their numbers are
   also internal only.
3. One informational run (E, two stacks) with a larger database, because runs C and D
   found the database limit. Its numbers are also internal only.
4. The final runs: the published numbers come only from these runs.

The README gives the options of the scripts. Each AWS run needs the approval of the owner
of the AWS account.

## Rules for the published numbers

- Each published number comes from a complete run of the released build (CDS 1.0.0, IS
  7.3.0 with the released CDS update), with the scripts of this branch.
- Do not select a lucky pass. For the headline deployment (Two Node 2 Core), run the
  capacity tests 3 times and publish the median. For the other deployments, run 1 time.
- Do not edit or smooth a number. Do not publish a number for a setup that no run tested.
- Keep the full results, also the weak results and the errors, in the internal report.
- Each table states the test conditions: the deployment, the data size, the rule set, the
  duration, and the warm-up time.

## Inputs (all runs)

| Input | Value |
|-------|-------|
| CDS | The 1.0.0 release pack for linux/amd64 (`-A cdd-linux-amd64-1.0.0.zip` and its `.sha256` file) |
| IS | IS 7.3.0 with the released CDS update (a pack with the CDS bundles, so no `-x`) |
| Seed | 100,000 profiles (70 % permanent, 30 % anonymous). The pilot also tests 1 million. |
| Base rule set | R6 (email, phone, NIC: exact rules) for T1 to T4 (`-u R6`). This is the recommended rule set. Confirm it before the final runs. |
| Same start state | `-X scenario` (restore the seed and restart CDS before each scenario) |
| Mode | Manual mode: create the stack in the CloudFormation console, then run the start script with `-O`. |

### Stack parameters

| Deployment | `CDSNodeCount` | `CDSInstanceType` | `ISNodeCount` | `ISInstanceType` | `CDSDBInstanceType` | `CDSNodeDiskGB` |
|------------|----------------|-------------------|---------------|------------------|---------------------|-----------------|
| Single Node 2 Core | 1 | `c6i.large` | 1 | `c6i.xlarge` | `db.m6i.2xlarge` | 60 |
| Two Node 2 Core | 2 | `c6i.large` | 2 | `c6i.xlarge` | `db.m6i.2xlarge` | 60 |
| Two Node 4 Core | 2 | `c6i.xlarge` | 2 | `c6i.xlarge` | `db.m6i.2xlarge` | 100 |

Keep the template defaults for the other parameters (nginx and bastion `c6i.xlarge`,
ActiveMQ `c6i.large`, IS database `db.m6i.large`, CDS database storage 100 GB).

### Start a run

Use the pattern folder of the deployment (`single-node` or `two-node-cluster`):

```bash
./test/performance/two-node-cluster/start-performance.sh -D -O <run dir>/deployment.env -o <run dir> \
  -k <key.pem> -n <IS 7.3.0 pack> -A <cdd-linux-amd64-1.0.0.zip> -- <test options>
```

Collect the results: run the same command with `-R` in place of `-D`.

To start a second run on the same stack, do these steps:

1. Collect the results of the first run with `-R`.
2. Move `<run dir>/results` and `<run dir>/nodes` to a new name, for example
   `results-pass1` and `nodes-pass1`. The next `-R` writes these folders again.
3. Start the run on the bastion node:

   ```bash
   ssh -F <run dir>/ssh_config bastion
   nohup ~/cds-perf/run-performance-tests.sh -m ~/cds-perf/test-metadata.json -S <seed count> -- \
     <test options> >~/cds-perf/run.log 2>&1 </dev/null &
   ```

4. Collect the results with `-R`.

## Part 1: pilot

Two stacks run at the same time. Each level runs 5 minutes with 1 minute of warm-up
(`-d 5 -w 1`).

### Questions

| Area | Question | Where to look |
|------|----------|---------------|
| Versions | Does the released IS 7.3.0 with the CDS update work with the suite? | The first levels of each run: the errors in `summary.csv` |
| Core and node | Does a 4-core CDS node give about 2 times the throughput of a 2-core node? | Stack A: T1 to T3 throughput, compared with the RC1 runs of Two Node 2 Core |
| Core and node | Is the database or IS the limit of Two Node 4 Core? | Stack A: `sar` CPU of the CDS, IS, and database nodes (`nodes/`), `db-by-level.csv` |
| Core and node | Can one bastion (`c6i.xlarge`) send more than 3,000 requests for each second? | Stack A: `t1_anonymous_profile_creation_rate` throughput compared with the rate, and the bastion CPU |
| Concurrency | Where is the knee of Two Node 4 Core: 100, 200, or 300 users? | Stack A: the throughput and p95 by level |
| Concurrency | Does the open model hold the rate? | Stack A: `*_rate` throughput compared with the rate |
| Tests | Is search fast enough to publish? Which search types? | Stack B: S1 to S4 |
| Tests | Do the fixed-rate sign-in and the matching backlog work? Where is the sign-in limit? | Stack B: `t4_login_sync_rate`, `t7_backlog_*` |
| Test data | How long does a seed of 1 million take? Does the throughput hold at 1 million? | Stack B, run B2: `seed.log`, `summary.csv` |
| Test data | How long does a restore take (100,000 and 1 million)? | `perf-test-cds.out`: the lines `Restored ... in N s` |
| Passes | How much do the results change from one pass to the next? | Stack B: the 3 levels of T1 at 50 users |
| Disk | How fast does the CDS log grow on 2-core and 4-core nodes? | `disk-usage.csv` |

### Stack A: Two Node 4 Core (about 5 hours, about USD 10)

Use the Two Node 4 Core parameters. Test options:

```
-d 5 -w 1 -u R6 -X scenario -c "25 50 100 200 300"
-i t1_anonymous_profile_creation,t2_profile_update,t3_registration_sync,t6_profile_link_exact
-e t2_profile_update_rate,t3_registration_sync_rate
-L "t6_profile_link_exact=50 100 200"
-L "t1_anonymous_profile_creation_rate=800 1600 2400 3200"
```

The run does these steps:

1. T1, T2, and T3 at 25, 50, 100, 200, and 300 users.
2. Account link (T6, rule set R6) at 50, 100, and 200 users.
3. T1 at the fixed rates 800 to 3,200 requests for each second.

### Stack B: Two Node 2 Core (about 9 hours, about USD 20)

Use the Two Node 2 Core parameters.

**Run B1 (100,000 profiles).** Test options:

```
-d 5 -w 1 -u R6 -X level
-i s1_,s2_,s3_,s4_,t4_login_sync_rate,t7_backlog_,t1_anonymous_profile_creation
-e t1_anonymous_profile_creation_rate
-L "t1_anonymous_profile_creation=50 50 50"
```

The run does these steps:

1. T1 at 50 users, 3 times, each from a restore. The difference between the 3 results is
   the pass-to-pass variation.
2. Fixed-rate sign-in at 50, 100, 200, 300, and 500 flows for each second.
3. The matching backlog with rule sets R6 and R7.
4. Search S1 to S4 at 10, 50, and 100 users.

**Snapshot of 100,000 profiles.** After you collect B1, do these steps:

1. On the bastion node, restore the seed:
   `python3 ~/cds-perf/perf/common/tools/cds-admin.py restore ~/cds-perf/seed-100000.dump`
2. In the RDS console, take a snapshot of the CDS database. Name it `cds-1-0-0-seed-100k`.
3. Keep a copy of `<run dir>/secrets.env`. CDS keeps the service credentials encrypted
   with the key in this file. A stack from the snapshot needs the same key.

**Run B2 (1 million profiles).** Start it on the bastion node (see "Start a run") with
`-S 1000000`. The runner restores the 100,000 seed and adds the rows 100,000 to 999,999.
Test options:

```
-d 5 -w 1 -u R6 -X scenario -c 50
-i t1_anonymous_profile_creation,t2_profile_update,t3_registration_sync,s1_,s2_,s4_
-e _rate
-L "s1_search_exact_email=50" -L "s2_search_fuzzy_name=50" -L "s4_list_by_last_name=50"
```

**Snapshot of 1 million profiles.** After you collect B2, restore
`~/cds-perf/seed-1000000.dump` and take the RDS snapshot `cds-1-0-0-seed-1m`, as for
100,000.

### Pilot decisions

| Decision | Proposed rule |
|----------|------|
| Two Node 4 Core in the matrix | Keep it if its peak throughput is 1.7 times or more the peak of Two Node 2 Core, and the CDS nodes are the limit (CPU 80 % or more). Else, use Three Node 2 Core. |
| User levels | 4 levels from low load to the knee, the same for all deployments. For example 10, 50, 100, 200. Add 300 if the knee of Two Node 4 Core is above 200. |
| Fixed rates | For each deployment, 25 %, 50 %, and 75 % of its peak throughput, to the nearest 50. |
| Search | Publish a search type only if its p95 at 50 users is below 100 ms with no errors. |
| Sign-in rates | The rates up to the last rate where the throughput is 95 % or more of the rate. |
| 1 million | Publish it as a second data size if the T1 to T3 throughput is 80 % or more of the 100,000 result. |
| Passes | The headline always gets 3 passes (the median). If the 3 pilot results differ by more than 5 %, the other deployments also get 3 passes. |
| Disk | If a 4-core node writes more than 3 GB of log in one hour, use 150 GB for `CDSNodeDiskGB`. |
| Snapshot reuse | The first final stack from a snapshot is the check. If CDS cannot call IS on that stack, seed it from zero (`CDSDBSnapshotId` empty). |

## Part 1b: informational runs C and D

The pilot used 5-minute levels. The final runs use 15-minute levels, and some risks show
only with the longer levels. Run C checks these risks on the headline deployment. Run D
shows if Three Node 2 Core scales before its final run. Both stacks start from the RDS
snapshot `cds-1-0-0-seed-100k` of pilot B.

| Run | Deployment | Questions | Time |
|-----|------------|-----------|------|
| C | Two Node 2 Core | 1. Can the broker hold the backlog of a 15-minute closed T3 level (more than 1 million jobs), and with which heap? 2. Where is the sign-in limit with the new poll backoff? 3. Can IS add the users of a 15-minute T6 level at 100 users (about 2.3 million) in an acceptable time? 4. Does a stack from the snapshot work with the saved `secrets.env`? 5. Do S1 and S4 give the same result with R6? | about 5 h |
| D | Three Node 2 Core | What is the peak of T1, T2, and T3 on three nodes? Which component is the limit? | about 3 h |

### Stack parameters (C and D)

As Two Node 2 Core in the table above, with these differences:

| Parameter | Run C | Run D |
|-----------|-------|-------|
| `CDSNodeCount` | 2 | **3** |
| `ActiveMQInstanceType` | **`c6i.xlarge`** | **`c6i.xlarge`** |
| `CDSDBSnapshotId` | `cds-1-0-0-seed-100k` | `cds-1-0-0-seed-100k` |
| `CDSDBPassword`, `ISDBPassword` | the values of pilot B | the values of pilot B |

Before the setup, copy the `secrets.env` of pilot B into the run directory. CDS needs its
`SERVICE_CREDENTIALS_ENCRYPTION_KEY`, and the database passwords in the file must match the
stack. Give `-s cds-1-0-0-seed-100k` to the start script: then it runs
`cds-admin.py forget-apps` before the enable step. The snapshot has the system application
IDs of the pilot B IS, and without this step IS cannot enable CDS (CDS-16002).

### Run C

Part 1 (the risks without a large backlog):

```
start-performance.sh -D ... -M c6i.xlarge -Q 5g -E db.m6i.2xlarge -s cds-1-0-0-seed-100k -- \
  -d 15 -w 5 -u R6 -X level -q 10 \
  -i t4_login_sync_rate,t6_profile_link_exact,s1_,s4_ \
  -L "t4_login_sync_rate=100 150 200 300" -L "t6_profile_link_exact=100" \
  -L "s1_search_exact_email=50" -L "s4_list_by_last_name=50"
```

Part 2 (the broker backlog, last, because a broker failure can stop the run). Start it on the
bastion node after part 1 is collected:

```
-d 15 -w 5 -u R6 -X level -q 60 -i t3_registration_sync -e _rate -L "t3_registration_sync=100"
```

`-q 60` lets the queue drain after the level, so that `queue.csv` shows the broker heap for
the full backlog and the drain.

### Run D

```
three-node-cluster/start-performance.sh -D ... -M c6i.xlarge -Q 5g -E db.m6i.2xlarge -s cds-1-0-0-seed-100k -- \
  -d 5 -w 1 -u R6 -X level -q 10 -c "10 50 100 200" \
  -i t1_anonymous_profile_creation,t2_profile_update,t3_registration_sync -e _rate
```

For both runs, record the CPU of the CDS database from CloudWatch (read only) for the time of
the run.

### Decisions from C and D

| Result | Decision |
|--------|----------|
| The broker holds the T3 backlog with a 5 GB heap | Use `c6i.xlarge` and `-Q 5g` for ActiveMQ in all final runs, and state the broker size in the test conditions. |
| The broker fails | Give the largest backlog that it held in the internal report. For the final runs, either a larger broker, or shorter closed T3 and T6 levels. Decide before the final runs. |
| The sign-in limit | The sign-in rates of the final runs: the rates up to the last sustained rate, and one rate above it. |
| The T6 user insert time | If it is more than 10 minutes for one level, make the IS users before the run, in one step. |
| The snapshot works | All final stacks start from the snapshot. |
| S1 and S4 with R6 differ by less than 5 % from R5 | Publish them with R6. |
| Three Node 2 Core: the T1 peak is 1.3 times or more the Two Node 2 Core peak | Keep it in the matrix. Its fixed rates are 25, 50, and 75 % of its run D peak. |
| Three Node 2 Core: less than 1.3 times | Name the limit (database or other). Ask the reviewers if the deployment stays in the matrix, before its final run. |

## Part 1c: informational run E

Runs C and D showed that the CDS database (db.m6i.2xlarge) is the limit of the larger
deployments: at the T1 peaks of Two Node 4 Core and Three Node 2 Core its CPU was 94 to
98 %, and the CDS nodes were at 68 to 77 %. Run E repeats the peak tests on a database with
2 times the CPU, on two stacks at the same time.

| Stack | Deployment | Questions | Time |
|-------|------------|-----------|------|
| E3 | Three Node 2 Core, db.m6i.4xlarge | Does Three Node 2 Core scale when the database has free CPU? Which component is the next limit? Does the sign-in limit change? | about 3 h |
| E2 | Two Node 2 Core, db.m6i.4xlarge | Was the Two Node 2 Core peak (1,630/s on db.m6i.2xlarge) limited by the database? With E3, this gives the factor of three nodes on the same database class. | about 3 h |

Two stacks can differ by about 10 % (S1 and S4 on stacks B and C). Read the factor of three
nodes together with the CPU of the CDS nodes and of the database.

### Stack parameters (E)

As run D, with these differences:

| Parameter | E3 | E2 |
|-----------|----|----|
| `CDSNodeCount` | 3 | **2** |
| `CDSDBInstanceType` | **`db.m6i.4xlarge`** | **`db.m6i.4xlarge`** |

### Commands

Both stacks run the same tests:

```
three-node-cluster/start-performance.sh -D ... -M c6i.xlarge -Q 5g -E db.m6i.4xlarge -s cds-1-0-0-seed-100k -- \
  -d 5 -w 1 -u R6 -X level -q 10 -c "50 100 200 300" \
  -i t1_anonymous_profile_creation,t2_profile_update,t3_registration_sync,s1_,s4_,t4_login_sync_rate \
  -e t1_anonymous_profile_creation_rate,t2_profile_update_rate,t3_registration_sync_rate \
  -L "s1_search_exact_email=50 100" -L "s4_list_by_last_name=50 100" -L "t4_login_sync_rate=150 250"
```

For E2, use `two-node-cluster/start-performance.sh`. The filters match substrings, so the
`-e` list removes the fixed-rate variants of T1 to T3, and T4 stays.

Record the CloudWatch metrics of both CDS databases (read only): `CPUUtilization` and
`DBLoad`, 1-minute period. Performance Insights shows the SQL that uses the most database
time.

### Decisions from E

P3 is the T1 peak of E3, and P2 is the T1 peak of E2.

| Result | Decision |
|--------|----------|
| P3 is 1.3 times P2 or more, and the database CPU at P3 is below 85 % | Keep Three Node 2 Core. Its database is db.m6i.4xlarge. Its fixed rates are 25, 50, and 75 % of P3. |
| P3 is less than 1.3 times P2 | Name the next limit. Publish Single and Two Node 2 Core only. |
| P2 is more than 1.1 times 1,630/s | The Two Node 2 Core headline on db.m6i.2xlarge was limited by the database. Use db.m6i.4xlarge for all final deployments, so that all deployments have the same database. |
| P2 is 1.1 times 1,630/s or less | Single and Two Node 2 Core keep db.m6i.2xlarge. State the database class with each deployment. |

Result of run E: P3 is 2,637/s and P2 is 1,704/s (1.55 times). At P3 the database CPU is 56
to 60 %, and the CDS nodes are at 91 to 100 %. P2 is 1.05 times 1,630/s. Thus Three Node 2
Core stays, on db.m6i.4xlarge, with the fixed rates 660, 1,320, and 1,980/s. Single and Two
Node 2 Core keep db.m6i.2xlarge. S4 uses 88 to 95 % of the database CPU on db.m6i.4xlarge,
so S4 is limited by the database in all deployments. State this with the S4 results.

## Part 2: final runs

Each level runs 15 minutes with 5 minutes of warm-up (`-d 15 -w 5`), as in the IS
publication. Use a stack from the 100,000 snapshot (`CDSDBSnapshotId`), and copy the
`secrets.env` of run B1 into the new run directory before the first setup.

### Run list for each deployment

Replace the levels in `< >` with the values of the pilot decisions.

**Pass 1: all tests.**

```
-d 15 -w 5 -u R6 -X scenario -c "<user levels>" -t "<T7 rates>"
-i t1_,t2_profile_update,t3_registration_sync,t4_login_sync,t6_profile_link_exact,t7_unification_r6,t7_unification_r7,t7_backlog_,s1_,s2_,s3_,s4_
-L "t1_anonymous_profile_creation_rate=<25 %> <50 %> <75 %>"
-L "t2_profile_update_rate=<25 %> <50 %> <75 %>"
-L "t3_registration_sync_rate=<25 %> <50 %> <75 %>"
-L "t4_login_sync_rate=<sign-in rates>"
-L "t6_profile_link_exact=<user levels up to the queue limit>"
```

Remove the search scenarios that the pilot excluded. The fixed rates come from the pilot
values. If the capacity of pass 1 is more than 10 % different from the pilot, change the
rates for the next deployment and tell the reviewers.

**Passes 2 and 3 (Two Node 2 Core only): the capacity tests again.**

```
-d 15 -w 5 -u R6 -X scenario -c "<user levels>"
-i t1_anonymous_profile_creation,t2_profile_update,t3_registration_sync,t4_login_sync
-e _rate
```

**1 million (only if the pilot decision is yes): Two Node 2 Core.** Use a stack from the 1
million snapshot, with `-S 1000000` and these options:

```
-d 15 -w 5 -u R6 -X scenario -c "<user levels>"
-i t1_anonymous_profile_creation,t2_profile_update,t3_registration_sync,s1_,s2_,s4_
-e _rate
```

### Time

The times include about 1 minute for each level for the restore and the queue drain.

| Run | Levels | Time |
|-----|--------|------|
| Pass 1, capacity (T1 to T4 at 4 levels, T6 at 3) | 19 | about 5 h |
| Pass 1, fixed rates (T1 to T3 at 3 rates, sign-in at 5) | 14 | about 4 h |
| Pass 1, matching (T7 R6 and R7 at 3 rates, 2 backlog levels) | 8 | about 2 h |
| Pass 1, search (S1 to S4 at 3 levels) | 12 | about 3 h |
| Passes 2 and 3 (Two Node 2 Core) | 2 x 16 | about 9 h |
| 1 million (Two Node 2 Core) | 18 | about 5 h |

With two stacks at the same time:

- Stack 1: Two Node 2 Core, pass 1, then passes 2 and 3, then 1 million. About 29 hours.
- Stack 2: Single Node 2 Core, pass 1, then Three Node 2 Core with db.m6i.4xlarge, pass 1
  (a new stack). About 28 hours.

Thus the final runs take about 1.5 days, and one more day stays in reserve for a run
that fails.

## Results to keep

For each run, keep the run directory without the secrets (`secrets.env`, `state.env`,
`*.pem`, `certs/`): `results/` (with `summary.csv`, `queue-summary.csv`,
`db-by-level.csv`, `disk-usage.csv`, `seed.log`) and `nodes/` (the `sar` data and the logs
of each node). The public tables use `summary.csv`. The internal report uses all of them.
