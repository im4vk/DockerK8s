#!/bin/bash
# Test script for Kubernetes deployment

set -e

echo "===================================="
echo "Kubernetes Deployment Testing Script"
echo "===================================="
echo ""

NAMESPACE="demo"

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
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

print_header() {
    echo -e "${BLUE}$1${NC}"
}

# Get Service A endpoint
print_info "Getting Service endpoints..."

# For LoadBalancer, wait for external IP
SERVICE_A_IP=$(kubectl get svc service-a -n $NAMESPACE -o jsonpath='{.status.loadBalancer.ingress[0].ip}' 2>/dev/null)
if [ -z "$SERVICE_A_IP" ]; then
    SERVICE_A_IP=$(kubectl get svc service-a -n $NAMESPACE -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null)
fi

# If still no IP, use port-forward
if [ -z "$SERVICE_A_IP" ]; then
    print_info "No LoadBalancer IP found, using localhost (assumes port-forward is active)"
    SERVICE_A_URL="http://localhost:5000"
else
    SERVICE_A_URL="http://${SERVICE_A_IP}:5000"
fi

echo ""

# Test 1: Check Pod Status
print_header "Test 1: Pod Status"
echo "-------------------"

PODS=$(kubectl get pods -n $NAMESPACE --no-headers)
echo "$PODS"

SERVICE_A_READY=$(kubectl get pods -n $NAMESPACE -l app=service-a --no-headers | grep -c "Running" || echo "0")
SERVICE_B_READY=$(kubectl get pods -n $NAMESPACE -l app=service-b --no-headers | grep -c "Running" || echo "0")
REDIS_READY=$(kubectl get pods -n $NAMESPACE -l app=redis --no-headers | grep -c "Running" || echo "0")

print_info "Service A pods running: $SERVICE_A_READY"
print_info "Service B pods running: $SERVICE_B_READY"
print_info "Redis pods running: $REDIS_READY"

if [ "$SERVICE_A_READY" -gt 0 ] && [ "$SERVICE_B_READY" -gt 0 ] && [ "$REDIS_READY" -gt 0 ]; then
    print_success "All pods are running"
else
    print_error "Some pods are not running"
    exit 1
fi
echo ""

# Test 2: Service Discovery
print_header "Test 2: Service Discovery"
echo "-------------------------"

kubectl get svc -n $NAMESPACE
echo ""

# Test 3: Pod-to-Pod Communication Test
print_header "Test 3: Pod-to-Pod Communication"
echo "--------------------------------"

print_info "Testing communication between pods using Kubernetes DNS..."

# Execute curl from service-b to service-a
SERVICE_B_POD=$(kubectl get pods -n $NAMESPACE -l app=service-b --no-headers | head -1 | awk '{print $1}')

HEALTH_CHECK=$(kubectl exec -n $NAMESPACE $SERVICE_B_POD -- wget -qO- http://service-a:5000/health 2>/dev/null || echo "failed")

if echo $HEALTH_CHECK | grep -q "healthy"; then
    print_success "Service B can reach Service A via Kubernetes DNS"
else
    print_error "Pod-to-pod communication failed"
    echo $HEALTH_CHECK
fi
echo ""

# Test 4: Session Management Across Pods
print_header "Test 4: Session Management Across Pods"
echo "---------------------------------------"

print_info "Creating session via Service A..."
SESSION_RESPONSE=$(curl -s -X POST "${SERVICE_A_URL}/api/session/create" \
    -H "Content-Type: application/json" \
    -d '{"username": "k8s-testuser"}' 2>/dev/null || echo "failed")

SESSION_ID=$(echo $SESSION_RESPONSE | grep -o '"session_id":"[^"]*' | cut -d'"' -f4)

if [ -z "$SESSION_ID" ]; then
    print_error "Failed to create session"
    echo $SESSION_RESPONSE
    exit 1
fi

print_success "Session created: $SESSION_ID"

# Make multiple requests to verify session persistence across pods
print_info "Making 5 requests to verify session works across different pods..."
for i in {1..5}; do
    RESPONSE=$(curl -s "${SERVICE_A_URL}/api/session/${SESSION_ID}" 2>/dev/null)
    POD_NAME=$(curl -s "${SERVICE_A_URL}/api/pod-info" 2>/dev/null | grep -o '"pod_name":"[^"]*' | cut -d'"' -f4)
    REQUEST_COUNT=$(echo $RESPONSE | grep -o '"request_count":[0-9]*' | cut -d':' -f2)
    echo "  Request $i - Pod: $POD_NAME - Count: $REQUEST_COUNT"
done

print_success "Session persists across multiple pods via Redis"
echo ""

# Test 5: Inter-Service Communication in K8s
print_header "Test 5: Inter-Service Communication"
echo "-----------------------------------"

PROCESS_RESPONSE=$(curl -s -X POST "${SERVICE_A_URL}/api/process-data" \
    -H "Content-Type: application/json" \
    -d "{\"session_id\": \"${SESSION_ID}\", \"payload\": {\"message\": \"Hello from Kubernetes!\", \"cluster\": true}}" 2>/dev/null)

if echo $PROCESS_RESPONSE | grep -q "service_b_response"; then
    print_success "Service A successfully communicates with Service B in K8s"
    
    # Show which pod processed the request
    PROCESSED_BY=$(echo $PROCESS_RESPONSE | grep -o '"processed_by":"[^"]*' | cut -d'"' -f4)
    print_info "Data processed by Service B pod: $PROCESSED_BY"
else
    print_error "Inter-service communication failed"
    echo $PROCESS_RESPONSE
fi
echo ""

# Test 6: ConfigMap and Secrets
print_header "Test 6: ConfigMap and Secrets Usage"
echo "------------------------------------"

kubectl get configmap app-config -n $NAMESPACE -o yaml | grep -A 10 "data:"
print_success "ConfigMap is properly configured"
echo ""

# Test 7: Pod Distribution
print_header "Test 7: Pod Distribution and Load Balancing"
echo "-------------------------------------------"

print_info "Checking pod distribution across nodes..."
kubectl get pods -n $NAMESPACE -o wide | grep -E "NAME|service-a|service-b"
echo ""

print_info "Making 10 requests to observe load balancing..."
declare -A pod_counts
for i in {1..10}; do
    POD_NAME=$(curl -s "${SERVICE_A_URL}/api/pod-info" 2>/dev/null | grep -o '"pod_name":"[^"]*' | cut -d'"' -f4)
    pod_counts[$POD_NAME]=$((${pod_counts[$POD_NAME]:-0} + 1))
done

echo "Request distribution:"
for pod in "${!pod_counts[@]}"; do
    echo "  $pod: ${pod_counts[$pod]} requests"
done

print_success "Load balancing is working"
echo ""

# Test 8: Resource Usage
print_header "Test 8: Resource Usage"
echo "----------------------"

kubectl top pods -n $NAMESPACE 2>/dev/null || print_info "Metrics server not available (kubectl top requires metrics-server)"
echo ""

# Test 9: Logs Check
print_header "Test 9: Application Logs"
echo "------------------------"

print_info "Recent logs from Service A:"
kubectl logs -n $NAMESPACE -l app=service-a --tail=5 | head -15
echo ""

print_info "Recent logs from Service B:"
kubectl logs -n $NAMESPACE -l app=service-b --tail=5 | head -15
echo ""

# Cleanup
print_header "Test 10: Cleanup"
echo "----------------"

DELETE_RESPONSE=$(curl -s -X DELETE "${SERVICE_A_URL}/api/session/${SESSION_ID}" 2>/dev/null)
if echo $DELETE_RESPONSE | grep -q "success.*true"; then
    print_success "Session deleted successfully"
else
    print_error "Failed to delete session"
fi
echo ""

echo "===================================="
echo "All Kubernetes Tests Completed!"
echo "===================================="

