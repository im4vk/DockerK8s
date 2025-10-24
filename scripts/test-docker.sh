#!/bin/bash
# Test script for Docker Compose deployment

set -e

echo "================================"
echo "Docker Compose Testing Script"
echo "================================"
echo ""

SERVICE_A_URL="http://localhost:5000"
SERVICE_B_URL="http://localhost:3001"

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_info() {
    echo -e "${YELLOW}ℹ $1${NC}"
}

# Test 1: Health checks
echo "Test 1: Health Checks"
echo "---------------------"

if curl -sf "${SERVICE_A_URL}/health" > /dev/null; then
    print_success "Service A is healthy"
else
    print_error "Service A health check failed"
    exit 1
fi

if curl -sf "${SERVICE_B_URL}/health" > /dev/null; then
    print_success "Service B is healthy"
else
    print_error "Service B health check failed"
    exit 1
fi
echo ""

# Test 2: Session Creation
echo "Test 2: Session Management"
echo "-------------------------"

SESSION_RESPONSE=$(curl -s -X POST "${SERVICE_A_URL}/api/session/create" \
    -H "Content-Type: application/json" \
    -d '{"username": "testuser"}')

SESSION_ID=$(echo $SESSION_RESPONSE | grep -o '"session_id":"[^"]*' | cut -d'"' -f4)

if [ -z "$SESSION_ID" ]; then
    print_error "Failed to create session"
    echo $SESSION_RESPONSE
    exit 1
fi

print_success "Session created: $SESSION_ID"

# Test 3: Session Retrieval
sleep 1
SESSION_DATA=$(curl -s "${SERVICE_A_URL}/api/session/${SESSION_ID}")
if echo $SESSION_DATA | grep -q "success.*true"; then
    print_success "Session retrieved successfully"
else
    print_error "Failed to retrieve session"
fi
echo ""

# Test 4: Inter-service communication
echo "Test 3: Inter-Service Communication"
echo "-----------------------------------"

PROCESS_RESPONSE=$(curl -s -X POST "${SERVICE_A_URL}/api/process-data" \
    -H "Content-Type: application/json" \
    -d "{\"session_id\": \"${SESSION_ID}\", \"payload\": {\"message\": \"Hello from Docker!\", \"value\": 42}}")

if echo $PROCESS_RESPONSE | grep -q "service_b_response"; then
    print_success "Service A successfully called Service B"
    print_info "Data was processed and returned"
else
    print_error "Inter-service communication failed"
    echo $PROCESS_RESPONSE
fi
echo ""

# Test 5: Service B calling Service A
echo "Test 4: Reverse Communication (B→A)"
echo "-----------------------------------"

VERIFY_RESPONSE=$(curl -s "${SERVICE_B_URL}/api/verify-session/${SESSION_ID}")
if echo $VERIFY_RESPONSE | grep -q "service_a_response"; then
    print_success "Service B successfully called Service A"
else
    print_error "Reverse communication failed"
fi
echo ""

# Test 6: Session Persistence
echo "Test 5: Session Persistence"
echo "---------------------------"

SESSIONS=$(curl -s "${SERVICE_A_URL}/api/sessions")
SESSION_COUNT=$(echo $SESSIONS | grep -o '"count":[0-9]*' | cut -d':' -f2)

print_info "Active sessions in Redis: $SESSION_COUNT"
if [ "$SESSION_COUNT" -ge 1 ]; then
    print_success "Sessions are persisted in Redis"
else
    print_error "Session persistence check failed"
fi
echo ""

# Test 7: Load Balancing (multiple requests)
echo "Test 6: Load Distribution"
echo "------------------------"

print_info "Making 10 requests to see pod distribution..."
for i in {1..10}; do
    POD_INFO=$(curl -s "${SERVICE_A_URL}/api/pod-info")
    POD_NAME=$(echo $POD_INFO | grep -o '"pod_name":"[^"]*' | cut -d'"' -f4)
    echo "Request $i handled by: $POD_NAME"
done
echo ""

# Test 8: Data Processing
echo "Test 7: Data Processing"
echo "----------------------"

CALC_RESPONSE=$(curl -s -X POST "${SERVICE_B_URL}/api/calculate" \
    -H "Content-Type: application/json" \
    -d '{"numbers": [1, 2, 3, 4, 5, 10, 20, 30]}')

if echo $CALC_RESPONSE | grep -q "average"; then
    print_success "Data processing successful"
    AVERAGE=$(echo $CALC_RESPONSE | grep -o '"average":[0-9.]*' | cut -d':' -f2)
    print_info "Calculated average: $AVERAGE"
else
    print_error "Data processing failed"
fi
echo ""

# Cleanup
echo "Test 8: Cleanup"
echo "--------------"

DELETE_RESPONSE=$(curl -s -X DELETE "${SERVICE_A_URL}/api/session/${SESSION_ID}")
if echo $DELETE_RESPONSE | grep -q "success.*true"; then
    print_success "Session deleted successfully"
else
    print_error "Failed to delete session"
fi
echo ""

echo "================================"
echo "All Tests Completed!"
echo "================================"

