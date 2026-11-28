/*
 * Copyright (c) 2026, Choreo Labs LLC. (https://choreolabs.com).
 *
 * Choreo Labs licenses this file to you under the Apache License,
 * Version 2.0 (the "License"); you may not use this file except
 * in compliance with the License.
 * You may obtain a copy of the License at
 *
 * http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing,
 * software distributed under the License is distributed on an
 * "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
 * KIND, either express or implied.  See the License for the
 * specific language governing permissions and limitations
 * under the License.
 */

package store

import (
	"testing"

	"github.com/stretchr/testify/require"

	"github.com/wso2/identity-customer-data-service/internal/identity_resolution/model"
	"github.com/wso2/identity-customer-data-service/internal/system/constants"
)

type storedTask struct {
	incoming, candidate, status string
	score                       float64
}

// tasksOfPair returns the review tasks between two profiles, in both directions.
func (e *indexEnv) tasksOfPair(t *testing.T, a, b string) []storedTask {
	t.Helper()
	rows, err := e.db.Query(`SELECT incoming_profile_id, candidate_profile_id, status, match_score
		FROM review_tasks WHERE (incoming_profile_id = ? AND candidate_profile_id = ?)
		   OR (incoming_profile_id = ? AND candidate_profile_id = ?)
		ORDER BY incoming_profile_id`, a, b, b, a)
	require.NoError(t, err)
	defer func() { _ = rows.Close() }()
	var tasks []storedTask
	for rows.Next() {
		var task storedTask
		require.NoError(t, rows.Scan(&task.incoming, &task.candidate, &task.status, &task.score))
		tasks = append(tasks, task)
	}
	require.NoError(t, rows.Err())
	return tasks
}

func pendingTask(incoming, candidate string, score float64) model.ReviewTask {
	return model.ReviewTask{IncomingProfileID: incoming, CandidateProfileID: candidate, MatchScore: score,
		Status: constants.ReviewStatusPending}
}

// TestAPendingMirrorTaskIsFlipped covers a pair whose reverse direction has a pending task. The pair
// keeps one task, in the direction of the new evaluation, with its score.
func TestAPendingMirrorTaskIsFlipped(t *testing.T) {
	env := newIndexEnv(t)
	env.addProfile(t, "a", "Colombo", "a@example.org")
	env.addProfile(t, "b", "Colombo", "b@example.org")

	require.NoError(t, InsertReviewTask(env.ctx, env.orgID, pendingTask("b", "a", 0.6)))
	require.NoError(t, InsertReviewTask(env.ctx, env.orgID, pendingTask("a", "b", 0.7)))

	require.Equal(t, []storedTask{{"a", "b", constants.ReviewStatusPending, 0.7}}, env.tasksOfPair(t, "a", "b"))
}

// TestAPendingMirrorTaskIsReplacedWhenTheDirectionHasACancelledRow covers a pair with a row in each
// direction: a merge cancelled a → b, and a later evaluation raised b → a. A flip of b → a would
// break the unique pair key. The pending b → a task is removed, and a → b is reopened with the new
// score.
func TestAPendingMirrorTaskIsReplacedWhenTheDirectionHasACancelledRow(t *testing.T) {
	env := newIndexEnv(t)
	env.addProfile(t, "a", "Colombo", "a@example.org")
	env.addProfile(t, "b", "Colombo", "b@example.org")

	require.NoError(t, InsertReviewTask(env.ctx, env.orgID, pendingTask("a", "b", 0.5)))
	_, err := CancelRelatedReviewTasks(env.ctx, "", "a", "b", constants.CanceledBySystem)
	require.NoError(t, err)
	require.NoError(t, InsertReviewTask(env.ctx, env.orgID, pendingTask("b", "a", 0.6)))

	require.NoError(t, InsertReviewTask(env.ctx, env.orgID, pendingTask("a", "b", 0.7)))

	require.Equal(t, []storedTask{{"a", "b", constants.ReviewStatusPending, 0.7}}, env.tasksOfPair(t, "a", "b"))
}
