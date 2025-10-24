# Testing Guide

This document provides detailed testing scenarios and expected results for the Docker & Kubernetes microservices demo.

## Test Scenarios

### Scenario 1: Session Persistence Across Pods

**Objective:** Verify that sessions are shared across multiple pod instances via Redis.

**Steps:**
1. Create a session via Service A
2. Make multiple requests to retrieve the session
3. Observe that different pods respond to each request
4. Verify session data remains consistent

**Expected Results:**
- Session ID returned on creation
- Same session data retrieved regardless of which pod responds
- Request count increments with each access
- Session persists for 1 hour (TTL)

**Docker Test:**
```bash
# Create session
SESSION_ID=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "test"}' | jq -r '.session_id')

# Multiple requests to different container instances
for i in {1..10}; do
  curl -s http://localhost:5000/api/session/$SESSION_ID | jq '.data.request_count'
done
```

**Kubernetes Test:**
```bash
# Create session
SESSION_ID=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "k8suser"}' | jq -r '.session_id')

# Check which pods respond
for i in {1..10}; do
  POD=$(curl -s http://localhost:5000/api/pod-info | jq -r '.pod_name')
  COUNT=$(curl -s http://localhost:5000/api/session/$SESSION_ID | jq -r '.data.request_count')
  echo "Pod: $POD - Count: $COUNT"
done
```

---

### Scenario 2: Service-to-Service Communication

**Objective:** Verify that Service A can successfully call Service B and receive processed data.

**Steps:**
1. Create a session in Service A
2. Send data from Service A to Service B via REST API
3. Service B processes the data and returns results
4. Verify Service A receives the processed response

**Expected Results:**
- Service A successfully calls Service B
- Data is processed (hash generated, metadata added)
- Response includes both Service A and Service B timestamps
- Pod information shows which Service B instance processed the request

**Test:**
```bash
SESSION_ID=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "commtest"}' | jq -r '.session_id')

curl -X POST http://localhost:5000/api/process-data \
  -H "Content-Type: application/json" \
  -d "{
    \"session_id\": \"$SESSION_ID\",
    \"payload\": {
      \"message\": \"Test message\",
      \"data\": [1, 2, 3, 4, 5]
    }
  }" | jq
```

---

### Scenario 3: Reverse Communication (Service B → Service A)

**Objective:** Verify that Service B can call Service A to verify sessions.

**Steps:**
1. Create a session via Service A
2. Call Service B's verify endpoint
3. Service B calls back to Service A to validate the session
4. Verify the round-trip communication

**Expected Results:**
- Service B successfully calls Service A
- Session is verified and returned
- Response includes data from both services

**Test:**
```bash
SESSION_ID=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "reversetest"}' | jq -r '.session_id')

curl -s http://localhost:3001/api/verify-session/$SESSION_ID | jq
```

---

### Scenario 4: Load Distribution

**Objective:** Verify that requests are distributed across multiple pod replicas.

**Steps:**
1. Make 50-100 requests to Service A
2. Track which pod handles each request
3. Analyze the distribution

**Expected Results:**
- Requests distributed across all available pods
- Roughly even distribution (may vary based on load balancer algorithm)
- No single pod handles all requests

**Test:**
```bash
# Run the stress test script
./scripts/stress-test.sh http://localhost:5000 50
```

---

### Scenario 5: Pod Failure Recovery

**Objective:** Verify that the system continues to function when a pod fails.

**Steps:**
1. Create a session
2. Delete one of the Service A pods
3. Verify the session is still accessible
4. Confirm Kubernetes restarts the pod

**Expected Results:**
- Session remains accessible after pod deletion
- Kubernetes automatically creates a replacement pod
- No data loss (session in Redis)
- Service continues with reduced capacity during restart

**Kubernetes Test:**
```bash
# Create session
SESSION_ID=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "failtest"}' | jq -r '.session_id')

# Delete a pod
POD=$(kubectl get pods -n demo -l app=service-a --no-headers | head -1 | awk '{print $1}')
kubectl delete pod -n demo $POD

# Verify session still accessible
sleep 5
curl -s http://localhost:5000/api/session/$SESSION_ID | jq

# Watch pod recreation
kubectl get pods -n demo -w
```

---

### Scenario 6: Data Processing

**Objective:** Verify Service B can process data and perform calculations.

**Steps:**
1. Send an array of numbers to Service B
2. Service B calculates statistics
3. Verify correct calculations

**Expected Results:**
- Correct sum, average, min, max
- Response includes pod information
- Fast processing time (<100ms)

**Test:**
```bash
curl -X POST http://localhost:3001/api/calculate \
  -H "Content-Type: application/json" \
  -d '{"numbers": [1, 2, 3, 4, 5, 10, 20, 30, 40, 50]}' | jq
```

**Expected Output:**
```json
{
  "success": true,
  "result": {
    "count": 10,
    "sum": 165,
    "average": 16.5,
    "min": 1,
    "max": 50,
    "processed_by": "service-b-xxx",
    "timestamp": "2025-10-01T..."
  }
}
```

---

### Scenario 7: Configuration Management

**Objective:** Verify that services receive configuration from ConfigMaps and Secrets.

**Steps:**
1. Check that services can resolve each other via configured URLs
2. Verify Redis connection using configured host/port
3. Confirm secrets are mounted correctly

**Expected Results:**
- Services communicate using Kubernetes DNS names
- Redis connection established using ConfigMap values
- Secret key loaded correctly

**Kubernetes Test:**
```bash
# Check ConfigMap
kubectl get configmap app-config -n demo -o yaml

# Check if service can reach Redis
POD=$(kubectl get pods -n demo -l app=service-a --no-headers | head -1 | awk '{print $1}')
kubectl exec -n demo $POD -- env | grep REDIS

# Verify health (which checks Redis)
curl -s http://localhost:5000/health | jq
```

---

### Scenario 8: Session Expiry

**Objective:** Verify that sessions expire after the TTL period.

**Steps:**
1. Create a session (1-hour TTL)
2. Verify session exists
3. Check Redis TTL
4. (Optional) Wait for expiry

**Expected Results:**
- Session initially accessible
- Redis shows TTL counting down
- Session returns 404 after expiry

**Test:**
```bash
SESSION_ID=$(curl -s -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "expiretest"}' | jq -r '.session_id')

# Check Redis TTL (in seconds)
docker-compose exec redis redis-cli TTL "session:$SESSION_ID"
# or
kubectl exec -n demo <redis-pod> -- redis-cli TTL "session:$SESSION_ID"
```

---

### Scenario 9: Health Checks

**Objective:** Verify that health check endpoints work correctly.

**Steps:**
1. Query health endpoints
2. Verify Redis connectivity status
3. Check that unhealthy pods are not sent traffic

**Expected Results:**
- Health endpoints return 200 OK
- Redis status reported correctly
- Kubernetes routes traffic only to healthy pods

**Test:**
```bash
# Service A health
curl -s http://localhost:5000/health | jq

# Service B health
curl -s http://localhost:3001/health | jq

# Kubernetes health
kubectl get pods -n demo
# All pods should show READY 1/1
```

---

### Scenario 10: Concurrent Operations

**Objective:** Verify system handles concurrent requests correctly.

**Steps:**
1. Create multiple sessions simultaneously
2. Process data on multiple sessions concurrently
3. Verify all operations complete successfully

**Expected Results:**
- All sessions created successfully
- No race conditions or data corruption
- Redis handles concurrent access correctly

**Test:**
```bash
# Create 20 sessions concurrently
for i in {1..20}; do
  curl -s -X POST http://localhost:5000/api/session/create \
    -H "Content-Type: application/json" \
    -d "{\"username\": \"concurrent_$i\"}" &
done
wait

# Check all sessions
curl -s http://localhost:5000/api/sessions | jq '.count'
```

---

## Performance Benchmarks

### Expected Response Times

- Health check: < 50ms
- Session creation: < 100ms
- Session retrieval: < 50ms
- Inter-service call: < 200ms
- Data processing: < 150ms

### Concurrency

The demo should handle:
- 100+ concurrent sessions
- 50+ requests/second per service
- Multiple pod replicas scaling horizontally

## Automated Test Execution

Run all tests automatically:

```bash
# Docker Compose
./scripts/test-docker.sh

# Kubernetes
./scripts/test-k8s.sh

# Load testing
./scripts/stress-test.sh http://localhost:5000 100
```

## Monitoring During Tests

### Docker Compose
```bash
# Watch logs
docker-compose logs -f

# Monitor resources
docker stats

# Check networks
docker network inspect dockerdemo_demo-network
```

### Kubernetes
```bash
# Watch pods
kubectl get pods -n demo -w

# Monitor logs
kubectl logs -n demo -l app=service-a -f

# Check events
kubectl get events -n demo --sort-by='.lastTimestamp'

# Resource usage
kubectl top pods -n demo
```

## Troubleshooting Failed Tests

### Session Not Found
- Check Redis is running: `docker-compose ps` or `kubectl get pods -n demo`
- Verify Redis connectivity in health check
- Check session hasn't expired

### Service Communication Failed
- Verify both services are running
- Check network connectivity
- Review service logs for errors
- Confirm service URLs in configuration

### Load Balancing Not Working
- Ensure multiple replicas are running
- Check service selector matches pod labels
- Verify no session affinity is configured

### Pod Not Ready
- Check liveness/readiness probe configuration
- Review pod logs for startup errors
- Verify resource limits aren't too restrictive

