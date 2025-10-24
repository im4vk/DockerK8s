# End-to-End Testing Guide

Complete step-by-step testing of every functionality in the Docker & Kubernetes demo.

## Prerequisites

**Start Docker:**
- macOS: Open Docker Desktop application
- Linux: `sudo systemctl start docker`
- Verify: `docker ps` should work without errors

## Test Setup

```bash
cd /Users/avinash.kumar2/Downloads/GenAI/beverage-alc-genai/dockerDemo

# Clean environment
docker-compose down -v

# Build and deploy
docker-compose build
docker-compose up -d

# Wait for services to be ready (30 seconds)
sleep 30

# Verify all containers are running
docker-compose ps
```

Expected output: All services should show "Up" status.

---

## Test 1: Health Check Endpoints

### Purpose
Verify that all services are running and healthy.

### Commands
```bash
echo "=== TEST 1: Health Checks ==="

# Service A Health
curl -s http://localhost:5000/health | jq

# Service B Health  
curl -s http://localhost:3001/health | jq
```

### Expected Results

**Service A:**
```json
{
  "service": "service-a",
  "status": "healthy",
  "redis": "healthy",
  "timestamp": "2025-10-01T..."
}
```

**Service B:**
```json
{
  "service": "service-b",
  "status": "healthy",
  "timestamp": "2025-10-01T..."
}
```

### Success Criteria
- ✅ Both services return HTTP 200
- ✅ Status is "healthy"
- ✅ Redis connection shows "healthy"

---

## Test 2: Session Creation

### Purpose
Verify that Service A can create a new user session and store it in Redis.

### Commands
```bash
echo "=== TEST 2: Session Creation ==="

# Create session
SESSION_RESPONSE=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "testuser123"}')

echo $SESSION_RESPONSE | jq

# Extract session ID for later tests
SESSION_ID=$(echo $SESSION_RESPONSE | jq -r '.session_id')
echo "Session ID: $SESSION_ID"
```

### Expected Results
```json
{
  "success": true,
  "session_id": "uuid-here",
  "message": "Session created successfully",
  "data": {
    "session_id": "uuid-here",
    "username": "testuser123",
    "created_at": "2025-10-01T...",
    "last_accessed": "2025-10-01T...",
    "request_count": 0
  }
}
```

### Success Criteria
- ✅ HTTP 201 status
- ✅ success: true
- ✅ Valid UUID returned as session_id
- ✅ Username matches input
- ✅ Timestamps are valid ISO 8601

### Verify in Redis
```bash
docker-compose exec redis redis-cli KEYS "session:*"
docker-compose exec redis redis-cli GET "session:$SESSION_ID"
docker-compose exec redis redis-cli TTL "session:$SESSION_ID"
```

Expected: Key exists with ~3600 second TTL

---

## Test 3: Session Retrieval

### Purpose
Verify that sessions can be retrieved by ID.

### Commands
```bash
echo "=== TEST 3: Session Retrieval ==="

# Get session (replace with your SESSION_ID)
curl -s http://localhost:5000/api/session/$SESSION_ID | jq
```

### Expected Results
```json
{
  "success": true,
  "data": {
    "session_id": "uuid-here",
    "username": "testuser123",
    "created_at": "2025-10-01T...",
    "last_accessed": "2025-10-01T...",
    "request_count": 1
  }
}
```

### Success Criteria
- ✅ HTTP 200 status
- ✅ success: true
- ✅ Session data matches created session
- ✅ request_count incremented to 1
- ✅ last_accessed timestamp updated

---

## Test 4: Session Persistence Across Multiple Requests

### Purpose
Verify that the same session persists across multiple API calls (demonstrating stateless pods with shared Redis storage).

### Commands
```bash
echo "=== TEST 4: Session Persistence ==="

# Make 5 requests and track request count
for i in {1..5}; do
  RESPONSE=$(curl -s http://localhost:5000/api/session/$SESSION_ID)
  COUNT=$(echo $RESPONSE | jq -r '.data.request_count')
  echo "Request $i - Count: $COUNT"
  sleep 1
done
```

### Expected Results
```
Request 1 - Count: 1
Request 2 - Count: 2
Request 3 - Count: 3
Request 4 - Count: 4
Request 5 - Count: 5
```

### Success Criteria
- ✅ Request count increments sequentially
- ✅ Same session data on each request
- ✅ No errors or session not found

---

## Test 5: List All Sessions

### Purpose
Verify that all active sessions can be listed.

### Commands
```bash
echo "=== TEST 5: List All Sessions ==="

# Create multiple sessions
curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "user1"}' | jq -r '.session_id'

curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "user2"}' | jq -r '.session_id'

curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "user3"}' | jq -r '.session_id'

# List all sessions
curl -s http://localhost:5000/api/sessions | jq
```

### Expected Results
```json
{
  "success": true,
  "count": 4,
  "sessions": [
    {"session_id": "...", "username": "testuser123", ...},
    {"session_id": "...", "username": "user1", ...},
    {"session_id": "...", "username": "user2", ...},
    {"session_id": "...", "username": "user3", ...}
  ]
}
```

### Success Criteria
- ✅ Count matches number of sessions
- ✅ All created sessions are listed
- ✅ Each session has complete data

---

## Test 6: Inter-Service Communication (A → B)

### Purpose
Verify that Service A can call Service B and receive processed data.

### Commands
```bash
echo "=== TEST 6: Service A calls Service B ==="

curl -s -X POST http://localhost:5000/api/process-data \
  -H "Content-Type: application/json" \
  -d "{
    \"session_id\": \"$SESSION_ID\",
    \"payload\": {
      \"message\": \"Hello from Service A!\",
      \"numbers\": [1, 2, 3, 4, 5],
      \"test\": true
    }
  }" | jq
```

### Expected Results
```json
{
  "success": true,
  "message": "Data processed by Service B",
  "service_a_timestamp": "2025-10-01T...",
  "service_b_response": {
    "success": true,
    "session_id": "uuid-here",
    "message": "Data processed successfully",
    "service_b_timestamp": "2025-10-01T...",
    "service_a_timestamp": "2025-10-01T...",
    "result": {
      "original": {...},
      "processed": {
        "message": "Hello from Service A!",
        "numbers": [1, 2, 3, 4, 5],
        "test": true,
        "processed_at": "2025-10-01T...",
        "processed_by": "demo-service-b",
        "word_count": 89,
        "hash": "md5-hash-here"
      }
    },
    "processing_time_ms": 100
  }
}
```

### Success Criteria
- ✅ HTTP 200 status
- ✅ Service B successfully received the data
- ✅ Data was processed (hash generated, metadata added)
- ✅ Both timestamps present
- ✅ Original data preserved
- ✅ Processed data contains additional fields

---

## Test 7: Reverse Communication (B → A)

### Purpose
Verify that Service B can call Service A to verify sessions.

### Commands
```bash
echo "=== TEST 7: Service B calls Service A ==="

curl -s http://localhost:3001/api/verify-session/$SESSION_ID | jq
```

### Expected Results
```json
{
  "success": true,
  "message": "Session verified with Service A",
  "service_b_timestamp": "2025-10-01T...",
  "service_a_response": {
    "success": true,
    "data": {
      "session_id": "uuid-here",
      "username": "testuser123",
      "created_at": "2025-10-01T...",
      "last_accessed": "2025-10-01T...",
      "request_count": 6
    }
  }
}
```

### Success Criteria
- ✅ HTTP 200 status
- ✅ Service B successfully called Service A
- ✅ Session verification succeeded
- ✅ Complete session data returned
- ✅ Request count incremented

---

## Test 8: Data Processing (Calculate)

### Purpose
Verify that Service B can process numerical data and perform calculations.

### Commands
```bash
echo "=== TEST 8: Data Processing ==="

curl -s -X POST http://localhost:3001/api/calculate \
  -H "Content-Type: application/json" \
  -d '{"numbers": [10, 20, 30, 40, 50, 100]}' | jq
```

### Expected Results
```json
{
  "success": true,
  "result": {
    "count": 6,
    "sum": 250,
    "average": 41.666666666666664,
    "min": 10,
    "max": 100,
    "processed_by": "demo-service-b",
    "timestamp": "2025-10-01T..."
  }
}
```

### Success Criteria
- ✅ HTTP 200 status
- ✅ Correct count (6)
- ✅ Correct sum (250)
- ✅ Correct average (41.67)
- ✅ Correct min (10) and max (100)
- ✅ Pod name included

### Edge Case Test
```bash
# Test with empty array
curl -s -X POST http://localhost:3001/api/calculate \
  -H "Content-Type: application/json" \
  -d '{"numbers": []}' | jq

# Test with negative numbers
curl -s -X POST http://localhost:3001/api/calculate \
  -H "Content-Type: application/json" \
  -d '{"numbers": [-10, -5, 0, 5, 10]}' | jq
```

---

## Test 9: Pod Information and Load Balancing

### Purpose
Verify that requests are distributed across multiple container instances.

### Commands
```bash
echo "=== TEST 9: Load Balancing ==="

# Scale up Service A
docker-compose up -d --scale service-a=3 --no-recreate

# Wait for containers to be ready
sleep 10

# Make 20 requests and track which pod handles each
declare -A pod_counts

for i in {1..20}; do
  POD_NAME=$(curl -s http://localhost:5000/api/pod-info | jq -r '.pod_name')
  pod_counts[$POD_NAME]=$((${pod_counts[$POD_NAME]:-0} + 1))
  echo "Request $i handled by: $POD_NAME"
done

echo ""
echo "Distribution Summary:"
for pod in "${!pod_counts[@]}"; do
  echo "$pod: ${pod_counts[$pod]} requests"
done
```

### Expected Results
```
Request 1 handled by: demo-service-a
Request 2 handled by: dockerdemo-service-a-1
Request 3 handled by: demo-service-a-replica
Request 4 handled by: demo-service-a
...

Distribution Summary:
demo-service-a: 7 requests
dockerdemo-service-a-1: 6 requests
demo-service-a-replica: 7 requests
```

### Success Criteria
- ✅ Multiple different pod names seen
- ✅ Requests distributed (roughly even)
- ✅ All pods receive some traffic
- ✅ Session still works across pods

---

## Test 10: Pod Metadata Injection

### Purpose
Verify that container/pod metadata is correctly injected.

### Commands
```bash
echo "=== TEST 10: Pod Metadata ==="

# Service A pod info
echo "Service A Pod Info:"
curl -s http://localhost:5000/api/pod-info | jq

# Service B pod info
echo "Service B Pod Info:"
curl -s http://localhost:3001/api/pod-info | jq
```

### Expected Results
```json
{
  "service": "service-a",
  "pod_name": "demo-service-a",
  "pod_ip": "172.x.x.x",
  "node_name": "unknown",
  "namespace": "default",
  "timestamp": "2025-10-01T..."
}
```

### Success Criteria
- ✅ Correct service name
- ✅ Pod name present
- ✅ Pod IP is valid
- ✅ Timestamp valid

---

## Test 11: Session Deletion

### Purpose
Verify that sessions can be properly deleted.

### Commands
```bash
echo "=== TEST 11: Session Deletion ==="

# Create a test session
DELETE_SESSION=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "to_delete"}' | jq -r '.session_id')

echo "Created session: $DELETE_SESSION"

# Verify it exists
curl -s http://localhost:5000/api/session/$DELETE_SESSION | jq '.success'

# Delete it
curl -s -X DELETE http://localhost:5000/api/session/$DELETE_SESSION | jq

# Try to retrieve (should fail)
curl -s http://localhost:5000/api/session/$DELETE_SESSION | jq
```

### Expected Results

**Delete Response:**
```json
{
  "success": true,
  "message": "Session deleted successfully"
}
```

**Retrieval After Delete:**
```json
{
  "success": false,
  "message": "Session not found or expired"
}
```

### Success Criteria
- ✅ Delete returns HTTP 200
- ✅ success: true on delete
- ✅ Retrieval fails with 404
- ✅ Key removed from Redis

### Verify in Redis
```bash
docker-compose exec redis redis-cli EXISTS "session:$DELETE_SESSION"
# Should return 0 (key doesn't exist)
```

---

## Test 12: Invalid Session Handling

### Purpose
Verify proper error handling for invalid/non-existent sessions.

### Commands
```bash
echo "=== TEST 12: Invalid Session Handling ==="

FAKE_SESSION="00000000-0000-0000-0000-000000000000"

# Try to get non-existent session
curl -s http://localhost:5000/api/session/$FAKE_SESSION | jq

# Try to process data with invalid session
curl -s -X POST http://localhost:5000/api/process-data \
  -H "Content-Type: application/json" \
  -d "{\"session_id\": \"$FAKE_SESSION\", \"payload\": {}}" | jq

# Try to delete non-existent session
curl -s -X DELETE http://localhost:5000/api/session/$FAKE_SESSION | jq
```

### Expected Results

**Get Non-existent:**
```json
{
  "success": false,
  "message": "Session not found or expired"
}
```

**Process with Invalid Session:**
```json
{
  "success": false,
  "message": "Invalid session"
}
```

**Delete Non-existent:**
```json
{
  "success": false,
  "message": "Session not found"
}
```

### Success Criteria
- ✅ Proper error messages
- ✅ No server crashes
- ✅ HTTP 404 status for not found
- ✅ HTTP 401 for invalid session

---

## Test 13: Network Communication

### Purpose
Verify container networking and service discovery.

### Commands
```bash
echo "=== TEST 13: Network Communication ==="

# Check Docker network
docker network ls | grep dockerdemo

# Inspect network
docker network inspect dockerdemo_demo-network | jq '.[0].Containers'

# Test DNS resolution from Service A to Service B
docker-compose exec service-a sh -c "ping -c 2 service-b"

# Test DNS resolution from Service B to Service A
docker-compose exec service-b sh -c "ping -c 2 service-a"

# Test Redis connectivity
docker-compose exec service-a sh -c "ping -c 2 redis"
```

### Expected Results
- Network exists with all containers attached
- Containers can ping each other by service name
- DNS resolution works correctly

### Success Criteria
- ✅ Network exists
- ✅ All containers in network
- ✅ Service names resolve to IPs
- ✅ Ping succeeds between services

---

## Test 14: Redis Data Persistence

### Purpose
Verify that Redis data persists and TTL works correctly.

### Commands
```bash
echo "=== TEST 14: Redis Persistence ==="

# Create a session
PERSIST_SESSION=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "persist_test"}' | jq -r '.session_id')

# Check TTL
docker-compose exec redis redis-cli TTL "session:$PERSIST_SESSION"

# Wait 5 seconds and check again
sleep 5
docker-compose exec redis redis-cli TTL "session:$PERSIST_SESSION"

# Get all session keys
docker-compose exec redis redis-cli KEYS "session:*"

# Count sessions
docker-compose exec redis redis-cli DBSIZE
```

### Expected Results
- Initial TTL: ~3600 seconds
- After 5 seconds: ~3595 seconds
- Keys exist in Redis
- Database size shows number of sessions

### Success Criteria
- ✅ TTL decrements over time
- ✅ Sessions stored with correct key format
- ✅ Data retrievable from Redis directly

---

## Test 15: Concurrent Session Operations

### Purpose
Verify system handles concurrent operations correctly.

### Commands
```bash
echo "=== TEST 15: Concurrent Operations ==="

# Create 10 sessions concurrently
echo "Creating 10 sessions concurrently..."
for i in {1..10}; do
  curl -s -X POST http://localhost:5000/api/session/create \
    -H "Content-Type: application/json" \
    -d "{\"username\": \"concurrent_user_$i\"}" > /dev/null &
done

wait
echo "All sessions created"

# Check total sessions
TOTAL=$(curl -s http://localhost:5000/api/sessions | jq -r '.count')
echo "Total sessions: $TOTAL"

# Process data on multiple sessions concurrently
echo "Processing data concurrently..."
SESSIONS=$(curl -s http://localhost:5000/api/sessions | jq -r '.sessions[].session_id')

for sid in $SESSIONS; do
  curl -s -X POST http://localhost:5000/api/process-data \
    -H "Content-Type: application/json" \
    -d "{\"session_id\": \"$sid\", \"payload\": {\"test\": $RANDOM}}" > /dev/null &
done

wait
echo "All processing complete"
```

### Expected Results
- All 10 sessions created successfully
- No race conditions or errors
- All processing operations succeed

### Success Criteria
- ✅ All concurrent creates succeed
- ✅ No duplicate session IDs
- ✅ All sessions accessible
- ✅ Concurrent processing succeeds

---

## Test 16: Service Restart and Recovery

### Purpose
Verify system recovers properly after service restart.

### Commands
```bash
echo "=== TEST 16: Service Restart ==="

# Create session
RESTART_SESSION=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "restart_test"}' | jq -r '.session_id')

echo "Session before restart: $RESTART_SESSION"

# Restart Service A
docker-compose restart service-a

# Wait for service to be ready
sleep 10

# Try to retrieve session (should still exist in Redis)
curl -s http://localhost:5000/api/session/$RESTART_SESSION | jq

# Create new session
NEW_SESSION=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "after_restart"}' | jq -r '.session_id')

echo "New session after restart: $NEW_SESSION"
```

### Expected Results
- Old session still accessible after restart
- New sessions can be created
- All functionality works

### Success Criteria
- ✅ Session survives Service A restart
- ✅ New sessions work after restart
- ✅ Redis connection re-established

---

## Test 17: Container Logs

### Purpose
Verify logging is working correctly.

### Commands
```bash
echo "=== TEST 17: Logging ==="

# Generate some activity
curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "log_test"}' > /dev/null

# Check Service A logs
echo "Service A Logs:"
docker-compose logs --tail=10 service-a

# Check Service B logs
echo "Service B Logs:"
docker-compose logs --tail=10 service-b

# Check Redis logs
echo "Redis Logs:"
docker-compose logs --tail=10 redis
```

### Expected Results
- Service A shows session creation logs
- Service B shows processing logs
- Redis shows connection logs
- Timestamps present

### Success Criteria
- ✅ Logs contain expected operations
- ✅ No error messages (unless intentional)
- ✅ Timestamps are correct
- ✅ Request/response logged

---

## Test 18: Resource Usage

### Purpose
Monitor resource consumption.

### Commands
```bash
echo "=== TEST 18: Resource Usage ==="

# Check container stats
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}"

# Check individual service resources
docker-compose exec service-a sh -c "ps aux"
docker-compose exec service-b sh -c "ps aux"
```

### Expected Results
```
NAME                    CPU %     MEM USAGE
demo-service-a          < 5%      < 100MB
demo-service-b          < 5%      < 100MB
demo-redis              < 2%      < 50MB
```

### Success Criteria
- ✅ CPU usage reasonable
- ✅ Memory usage within limits
- ✅ No memory leaks
- ✅ Resources stable over time

---

## Test 19: Complete Workflow

### Purpose
Test complete end-to-end user workflow.

### Commands
```bash
echo "=== TEST 19: Complete Workflow ==="

# 1. User creates session
echo "Step 1: Create session"
WORKFLOW_SESSION=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "workflow_user"}' | jq -r '.session_id')
echo "Session: $WORKFLOW_SESSION"

# 2. User sends data for processing
echo "Step 2: Process data"
PROCESS_RESULT=$(curl -s -X POST http://localhost:5000/api/process-data \
  -H "Content-Type: application/json" \
  -d "{
    \"session_id\": \"$WORKFLOW_SESSION\",
    \"payload\": {
      \"action\": \"analyze\",
      \"data\": [100, 200, 300, 400, 500]
    }
  }")
echo $PROCESS_RESULT | jq '.service_b_response.result.processed.hash'

# 3. Calculate statistics
echo "Step 3: Calculate statistics"
CALC_RESULT=$(curl -s -X POST http://localhost:3001/api/calculate \
  -H "Content-Type: application/json" \
  -d '{"numbers": [100, 200, 300, 400, 500]}')
echo $CALC_RESULT | jq '.result'

# 4. Verify session from Service B
echo "Step 4: Verify session"
VERIFY_RESULT=$(curl -s http://localhost:3001/api/verify-session/$WORKFLOW_SESSION)
echo $VERIFY_RESULT | jq '.success'

# 5. Check session access count
echo "Step 5: Check access count"
SESSION_DATA=$(curl -s http://localhost:5000/api/session/$WORKFLOW_SESSION)
echo $SESSION_DATA | jq '.data.request_count'

# 6. Clean up - delete session
echo "Step 6: Delete session"
curl -s -X DELETE http://localhost:5000/api/session/$WORKFLOW_SESSION | jq '.success'
```

### Expected Results
Complete workflow executes without errors:
1. Session created successfully
2. Data processed by Service B
3. Statistics calculated correctly
4. Session verified successfully
5. Access count incremented
6. Session deleted successfully

### Success Criteria
- ✅ All steps complete without errors
- ✅ Data flows correctly between services
- ✅ Session state maintained throughout
- ✅ Clean deletion at the end

---

## Test 20: Cleanup and Verification

### Purpose
Clean up test environment and verify clean state.

### Commands
```bash
echo "=== TEST 20: Cleanup ==="

# Show all sessions before cleanup
echo "Sessions before cleanup:"
curl -s http://localhost:5000/api/sessions | jq '.count'

# Delete all sessions
for sid in $(curl -s http://localhost:5000/api/sessions | jq -r '.sessions[].session_id'); do
  curl -s -X DELETE http://localhost:5000/api/session/$sid
  echo "Deleted: $sid"
done

# Verify cleanup
echo "Sessions after cleanup:"
curl -s http://localhost:5000/api/sessions | jq '.count'

# Check Redis is empty
docker-compose exec redis redis-cli KEYS "session:*"

# Stop all services
docker-compose down -v

echo "Cleanup complete!"
```

### Expected Results
- All sessions deleted
- Redis has no session keys
- Containers stopped and removed
- Volumes removed

### Success Criteria
- ✅ Session count is 0
- ✅ No keys in Redis
- ✅ All containers stopped
- ✅ Clean exit

---

## Summary Checklist

After completing all tests, verify:

- [ ] ✅ Health checks pass
- [ ] ✅ Sessions create, retrieve, update, delete
- [ ] ✅ Session persistence works
- [ ] ✅ Inter-service communication (A→B)
- [ ] ✅ Reverse communication (B→A)
- [ ] ✅ Data processing and calculations
- [ ] ✅ Load balancing across containers
- [ ] ✅ Pod metadata injection
- [ ] ✅ Error handling for invalid inputs
- [ ] ✅ Network communication
- [ ] ✅ Redis persistence and TTL
- [ ] ✅ Concurrent operations
- [ ] ✅ Service restart recovery
- [ ] ✅ Logging functionality
- [ ] ✅ Resource usage acceptable
- [ ] ✅ Complete workflow executes
- [ ] ✅ Cleanup successful

## Run All Tests Automatically

```bash
# Use the automated test script
cd /Users/avinash.kumar2/Downloads/GenAI/beverage-alc-genai/dockerDemo
./scripts/test-docker.sh
```

## Troubleshooting

**If any test fails:**

1. Check logs: `docker-compose logs service-a service-b redis`
2. Verify containers running: `docker-compose ps`
3. Check network: `docker network inspect dockerdemo_demo-network`
4. Restart services: `docker-compose restart`
5. Clean rebuild: `docker-compose down -v && docker-compose up -d --build`

## Next Steps

Once Docker tests pass, run the same tests on Kubernetes:

```bash
./scripts/deploy-k8s.sh
kubectl port-forward -n demo svc/service-a 5000:5000
./scripts/test-k8s.sh
```

