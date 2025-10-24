#!/bin/bash
# Stress test for load balancing and session management

echo "================================"
echo "Load Testing Script"
echo "================================"
echo ""

SERVICE_A_URL="${1:-http://localhost:5000}"
NUM_REQUESTS="${2:-100}"

echo "Target: $SERVICE_A_URL"
echo "Requests: $NUM_REQUESTS"
echo ""

# Test concurrent session creation
echo "Test 1: Concurrent Session Creation"
echo "-----------------------------------"

START_TIME=$(date +%s)

for i in $(seq 1 $NUM_REQUESTS); do
    curl -s -X POST "${SERVICE_A_URL}/api/session/create" \
        -H "Content-Type: application/json" \
        -d "{\"username\": \"user_${i}\"}" > /dev/null &
    
    if [ $((i % 10)) -eq 0 ]; then
        echo "Created $i sessions..."
    fi
done

wait

END_TIME=$(date +%s)
DURATION=$((END_TIME - START_TIME))

echo "Created $NUM_REQUESTS sessions in $DURATION seconds"
echo "Rate: $((NUM_REQUESTS / DURATION)) sessions/second"
echo ""

# Check session distribution
echo "Test 2: Pod Distribution Analysis"
echo "---------------------------------"

declare -A pod_distribution

for i in $(seq 1 50); do
    POD_INFO=$(curl -s "${SERVICE_A_URL}/api/pod-info")
    POD_NAME=$(echo $POD_INFO | grep -o '"pod_name":"[^"]*' | cut -d'"' -f4)
    pod_distribution[$POD_NAME]=$((${pod_distribution[$POD_NAME]:-0} + 1))
done

echo "Request distribution across pods:"
for pod in "${!pod_distribution[@]}"; do
    COUNT=${pod_distribution[$pod]}
    BAR=$(printf '=%.0s' $(seq 1 $((COUNT / 2))))
    echo "  $pod: $COUNT $BAR"
done

echo ""
echo "================================"
echo "Load Test Complete"
echo "================================"

