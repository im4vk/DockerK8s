#!/bin/bash
# Deploy to Kubernetes

set -e

echo "===================================="
echo "Kubernetes Deployment Script"
echo "===================================="
echo ""

NAMESPACE="demo"

# Check if kubectl is installed
if ! command -v kubectl &> /dev/null; then
    echo "Error: kubectl is not installed"
    exit 1
fi

cd "$(dirname "$0")/.."

# Build Docker images (assuming local K8s like minikube/kind)
echo "Building Docker images..."
docker build -t service-a:latest ./service-a
docker build -t service-b:latest ./service-b

# If using minikube, load images
if command -v minikube &> /dev/null && minikube status &> /dev/null; then
    echo ""
    echo "Loading images into minikube..."
    minikube image load service-a:latest
    minikube image load service-b:latest
fi

# If using kind, load images
if command -v kind &> /dev/null; then
    CLUSTER_NAME=$(kind get clusters 2>/dev/null | head -1)
    if [ ! -z "$CLUSTER_NAME" ]; then
        echo ""
        echo "Loading images into kind cluster: $CLUSTER_NAME..."
        kind load docker-image service-a:latest --name $CLUSTER_NAME
        kind load docker-image service-b:latest --name $CLUSTER_NAME
    fi
fi

echo ""
echo "Applying Kubernetes manifests..."

# Create namespace
kubectl apply -f k8s/namespace.yaml

# Apply configurations
kubectl apply -f k8s/configmap.yaml
kubectl apply -f k8s/secret.yaml

# Apply storage
kubectl apply -f k8s/redis-pvc.yaml

# Deploy services
kubectl apply -f k8s/redis-deployment.yaml
kubectl apply -f k8s/service-a-deployment.yaml
kubectl apply -f k8s/service-b-deployment.yaml

echo ""
echo "Waiting for pods to be ready..."
kubectl wait --for=condition=ready pod -l app=redis -n $NAMESPACE --timeout=120s
kubectl wait --for=condition=ready pod -l app=service-a -n $NAMESPACE --timeout=120s
kubectl wait --for=condition=ready pod -l app=service-b -n $NAMESPACE --timeout=120s

echo ""
echo "Deployment Status:"
kubectl get pods -n $NAMESPACE
echo ""
kubectl get svc -n $NAMESPACE

echo ""
echo "===================================="
echo "Deployment Complete!"
echo "===================================="
echo ""
echo "To access Service A:"
echo "  kubectl port-forward -n $NAMESPACE svc/service-a 5000:5000"
echo ""
echo "To view logs:"
echo "  kubectl logs -n $NAMESPACE -l app=service-a --follow"
echo ""
echo "To run tests:"
echo "  ./scripts/test-k8s.sh"
echo ""
echo "To cleanup:"
echo "  kubectl delete namespace $NAMESPACE"

