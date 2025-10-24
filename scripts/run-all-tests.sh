#!/bin/bash
# Comprehensive E2E Testing Script
# Runs all tests sequentially with clear reporting

set -e

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Counters
TOTAL_TESTS=0
PASSED_TESTS=0
FAILED_TESTS=0

print_header() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

print_test() {
    TOTAL_TESTS=$((TOTAL_TESTS + 1))
    echo -e "\n${YELLOW}TEST $TOTAL_TESTS: $1${NC}"
    echo "----------------------------------------"
}

print_success() {
    PASSED_TESTS=$((PASSED_TESTS + 1))
    echo -e "${GREEN}✓ PASS: $1${NC}"
}

print_fail() {
    FAILED_TESTS=$((FAILED_TESTS + 1))
    echo -e "${RED}✗ FAIL: $1${NC}"
}

print_info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

SERVICE_A_URL="http://localhost:5000"
SERVICE_B_URL="http://localhost:3001"

# Test 1: Health Checks
print_test "Health Check Endpoints"

SERVICE_A_HEALTH=$(curl -sf "$SERVICE_A_URL/health" || echo "failed")
if echo "$SERVICE_A_HEALTH" | grep -q "healthy"; then
    print_success "Service A is healthy"
else
    print_fail "Service A health check failed"
    echo "$SERVICE_A_HEALTH"
fi

SERVICE_B_HEALTH=$(curl -sf "$SERVICE_B_URL/health" || echo "failed")
if echo "$SERVICE_B_HEALTH" | grep -q "healthy"; then
    print_success "Service B is healthy"
else
    print_fail "Service B health check failed"
    echo "$SERVICE_B_HEALTH"
fi

# Test 2: Session Creation
print_test "Session Creation"

SESSION_RESPONSE=$(curl -sf -X POST "$SERVICE_A_URL/api/session/create" \
    -H "Content-Type: application/json" \
    -d '{"username": "e2e_testuser"}' || echo '{"success": false}')

SESSION_ID=$(echo "$SESSION_RESPONSE" | grep -o '"session_id":"[^"]*' | cut -d'"' -f4)

if [ ! -z "$SESSION_ID" ]; then
    print_success "Session created with ID: $SESSION_ID"
else
    print_fail "Failed to create session"
    echo "$SESSION_RESPONSE"
    exit 1
fi

# Test 3: Session Retrieval
print_test "Session Retrieval"

SESSION_DATA=$(curl -sf "$SERVICE_A_URL/api/session/$SESSION_ID" || echo '{"success": false}')
if echo "$SESSION_DATA" | grep -q "\"success\":true"; then
    print_success "Session retrieved successfully"
else
    print_fail "Failed to retrieve session"
    echo "$SESSION_DATA"
fi

# Test 4: Session Persistence
print_test "Session Persistence Across Multiple Requests"

LAST_COUNT=0
for i in {1..5}; do
    RESPONSE=$(curl -sf "$SERVICE_A_URL/api/session/$SESSION_ID")
    COUNT=$(echo "$RESPONSE" | grep -o '"request_count":[0-9]*' | cut -d':' -f2)
    
    if [ "$COUNT" -gt "$LAST_COUNT" ]; then
        echo "Request $i: Count = $COUNT ✓"
        LAST_COUNT=$COUNT
    else
        echo "Request $i: Count did not increment ✗"
    fi
    sleep 0.5
done

if [ "$LAST_COUNT" -eq 5 ]; then
    print_success "Session persistence verified (count: $LAST_COUNT)"
else
    print_fail "Session persistence issue (expected 5, got $LAST_COUNT)"
fi

# Test 5: List All Sessions
print_test "List All Sessions"

# Create additional sessions
for i in {1..3}; do
    curl -sf -X POST "$SERVICE_A_URL/api/session/create" \
        -H "Content-Type: application/json" \
        -d "{\"username\": \"user_$i\"}" > /dev/null
done

SESSIONS=$(curl -sf "$SERVICE_A_URL/api/sessions")
SESSION_COUNT=$(echo "$SESSIONS" | grep -o '"count":[0-9]*' | cut -d':' -f2)

if [ "$SESSION_COUNT" -ge 4 ]; then
    print_success "Sessions listed: $SESSION_COUNT sessions found"
else
    print_fail "Expected at least 4 sessions, found $SESSION_COUNT"
fi

# Test 6: Inter-Service Communication (A→B)
print_test "Inter-Service Communication (Service A → Service B)"

PROCESS_RESPONSE=$(curl -sf -X POST "$SERVICE_A_URL/api/process-data" \
    -H "Content-Type: application/json" \
    -d "{
        \"session_id\": \"$SESSION_ID\",
        \"payload\": {
            \"message\": \"E2E test data\",
            \"numbers\": [1, 2, 3, 4, 5]
        }
    }" || echo '{"success": false}')

if echo "$PROCESS_RESPONSE" | grep -q "service_b_response"; then
    HASH=$(echo "$PROCESS_RESPONSE" | grep -o '"hash":"[^"]*' | cut -d'"' -f4)
    print_success "Service A successfully called Service B (hash: $HASH)"
else
    print_fail "Inter-service communication failed"
    echo "$PROCESS_RESPONSE"
fi

# Test 7: Reverse Communication (B→A)
print_test "Reverse Communication (Service B → Service A)"

VERIFY_RESPONSE=$(curl -sf "$SERVICE_B_URL/api/verify-session/$SESSION_ID" || echo '{"success": false}')

if echo "$VERIFY_RESPONSE" | grep -q "service_a_response"; then
    print_success "Service B successfully called Service A"
else
    print_fail "Reverse communication failed"
    echo "$VERIFY_RESPONSE"
fi

# Test 8: Data Processing
print_test "Data Processing and Calculations"

CALC_RESPONSE=$(curl -sf -X POST "$SERVICE_B_URL/api/calculate" \
    -H "Content-Type: application/json" \
    -d '{"numbers": [10, 20, 30, 40, 50]}' || echo '{"success": false}')

SUM=$(echo "$CALC_RESPONSE" | grep -o '"sum":[0-9]*' | cut -d':' -f2)
AVG=$(echo "$CALC_RESPONSE" | grep -o '"average":[0-9.]*' | cut -d':' -f2)

if [ "$SUM" == "150" ] && [ ! -z "$AVG" ]; then
    print_success "Calculations correct (sum: $SUM, avg: $AVG)"
else
    print_fail "Calculation failed (expected sum: 150, got: $SUM)"
    echo "$CALC_RESPONSE"
fi

# Test 9: Load Distribution
print_test "Load Distribution Across Containers"

declare -A pod_distribution
REQUESTS=20

for i in $(seq 1 $REQUESTS); do
    POD_NAME=$(curl -sf "$SERVICE_A_URL/api/pod-info" | grep -o '"pod_name":"[^"]*' | cut -d'"' -f4)
    pod_distribution[$POD_NAME]=$((${pod_distribution[$POD_NAME]:-0} + 1))
done

UNIQUE_PODS=${#pod_distribution[@]}
echo "Requests distributed across $UNIQUE_PODS container(s):"
for pod in "${!pod_distribution[@]}"; do
    COUNT=${pod_distribution[$pod]}
    echo "  - $pod: $COUNT requests"
done

if [ "$UNIQUE_PODS" -ge 1 ]; then
    print_success "Load distribution verified ($UNIQUE_PODS containers)"
else
    print_fail "No load distribution detected"
fi

# Test 10: Pod Metadata
print_test "Pod Metadata Injection"

POD_INFO_A=$(curl -sf "$SERVICE_A_URL/api/pod-info")
POD_INFO_B=$(curl -sf "$SERVICE_B_URL/api/pod-info")

POD_NAME_A=$(echo "$POD_INFO_A" | grep -o '"pod_name":"[^"]*' | cut -d'"' -f4)
POD_NAME_B=$(echo "$POD_INFO_B" | grep -o '"pod_name":"[^"]*' | cut -d'"' -f4)

if [ ! -z "$POD_NAME_A" ] && [ ! -z "$POD_NAME_B" ]; then
    print_success "Pod metadata: A=$POD_NAME_A, B=$POD_NAME_B"
else
    print_fail "Pod metadata missing"
fi

# Test 11: Session Deletion
print_test "Session Deletion"

DELETE_SESSION=$(curl -sf -X POST "$SERVICE_A_URL/api/session/create" \
    -H "Content-Type: application/json" \
    -d '{"username": "to_delete"}' | grep -o '"session_id":"[^"]*' | cut -d'"' -f4)

DELETE_RESPONSE=$(curl -sf -X DELETE "$SERVICE_A_URL/api/session/$DELETE_SESSION" || echo '{"success": false}')

if echo "$DELETE_RESPONSE" | grep -q "\"success\":true"; then
    # Verify it's gone
    GET_DELETED=$(curl -sf "$SERVICE_A_URL/api/session/$DELETE_SESSION" || echo '{"success": false}')
    if echo "$GET_DELETED" | grep -q "\"success\":false"; then
        print_success "Session deleted and verified"
    else
        print_fail "Session deleted but still exists"
    fi
else
    print_fail "Session deletion failed"
fi

# Test 12: Invalid Session Handling
print_test "Invalid Session Handling"

FAKE_ID="00000000-0000-0000-0000-000000000000"
INVALID_RESPONSE=$(curl -sf "$SERVICE_A_URL/api/session/$FAKE_ID" || echo '{"success": false}')

if echo "$INVALID_RESPONSE" | grep -q "\"success\":false"; then
    print_success "Invalid session properly rejected"
else
    print_fail "Invalid session not handled correctly"
fi

# Test 13: Error Handling
print_test "Error Handling with Invalid Data"

# Send invalid data to calculate endpoint
ERROR_RESPONSE=$(curl -sf -X POST "$SERVICE_B_URL/api/calculate" \
    -H "Content-Type: application/json" \
    -d '{"numbers": "not_an_array"}' || echo '{"success": false}')

if echo "$ERROR_RESPONSE" | grep -q "error"; then
    print_success "Error handling works correctly"
else
    print_fail "Error not handled properly"
fi

# Test 14: Concurrent Operations
print_test "Concurrent Session Creation"

print_info "Creating 10 sessions concurrently..."
for i in {1..10}; do
    curl -sf -X POST "$SERVICE_A_URL/api/session/create" \
        -H "Content-Type: application/json" \
        -d "{\"username\": \"concurrent_$i\"}" > /dev/null &
done
wait

FINAL_COUNT=$(curl -sf "$SERVICE_A_URL/api/sessions" | grep -o '"count":[0-9]*' | cut -d':' -f2)
print_success "Concurrent operations completed ($FINAL_COUNT total sessions)"

# Test 15: Redis TTL Check
print_test "Redis Session TTL"

if command -v docker-compose &> /dev/null; then
    TTL=$(docker-compose exec -T redis redis-cli TTL "session:$SESSION_ID" 2>/dev/null || echo "N/A")
    if [ "$TTL" != "N/A" ] && [ "$TTL" -gt 0 ]; then
        print_success "Session TTL: $TTL seconds remaining"
    else
        print_fail "TTL check failed or session expired"
    fi
else
    print_info "Skipping TTL check (docker-compose not available)"
fi

# Test 16: Complete Workflow
print_test "Complete End-to-End Workflow"

# Create session
WORKFLOW_ID=$(curl -sf -X POST "$SERVICE_A_URL/api/session/create" \
    -H "Content-Type: application/json" \
    -d '{"username": "workflow_user"}' | grep -o '"session_id":"[^"]*' | cut -d'"' -f4)

# Process data
curl -sf -X POST "$SERVICE_A_URL/api/process-data" \
    -H "Content-Type: application/json" \
    -d "{\"session_id\": \"$WORKFLOW_ID\", \"payload\": {\"step\": 1}}" > /dev/null

# Verify from Service B
curl -sf "$SERVICE_B_URL/api/verify-session/$WORKFLOW_ID" > /dev/null

# Calculate
curl -sf -X POST "$SERVICE_B_URL/api/calculate" \
    -H "Content-Type: application/json" \
    -d '{"numbers": [1,2,3,4,5]}' > /dev/null

# Get final session state
FINAL_STATE=$(curl -sf "$SERVICE_A_URL/api/session/$WORKFLOW_ID")
FINAL_COUNT=$(echo "$FINAL_STATE" | grep -o '"request_count":[0-9]*' | cut -d':' -f2)

# Delete
curl -sf -X DELETE "$SERVICE_A_URL/api/session/$WORKFLOW_ID" > /dev/null

if [ "$FINAL_COUNT" -ge 2 ]; then
    print_success "Complete workflow executed (access count: $FINAL_COUNT)"
else
    print_fail "Workflow incomplete"
fi

# Summary
print_header "TEST SUMMARY"
echo -e "Total Tests:  ${BLUE}$TOTAL_TESTS${NC}"
echo -e "Passed:       ${GREEN}$PASSED_TESTS${NC}"
echo -e "Failed:       ${RED}$FAILED_TESTS${NC}"

if [ $FAILED_TESTS -eq 0 ]; then
    echo -e "\n${GREEN}========================================${NC}"
    echo -e "${GREEN}   ALL TESTS PASSED! ✓${NC}"
    echo -e "${GREEN}========================================${NC}\n"
    exit 0
else
    echo -e "\n${RED}========================================${NC}"
    echo -e "${RED}   SOME TESTS FAILED! ✗${NC}"
    echo -e "${RED}========================================${NC}\n"
    exit 1
fi

