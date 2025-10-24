# Quick Start Guide

Get the demo running in under 5 minutes!

## Choose Your Path

### 🐳 Docker Compose (Recommended for First-Time)

**Prerequisites:** Docker Desktop or Docker Engine with Docker Compose

```bash
# 1. Navigate to demo directory
cd dockerDemo

# 2. Deploy everything
./scripts/deploy-docker.sh

# 3. Wait 10 seconds for services to start, then test
./scripts/test-docker.sh

# 4. Access services
# Service A: http://localhost:5000
# Service B: http://localhost:3001
```

**That's it! 🎉**

### ☸️ Kubernetes (For K8s Learning)

**Prerequisites:** kubectl + (minikube OR kind OR any K8s cluster)

```bash
# 1. Start your cluster (if using minikube)
minikube start

# 2. Navigate to demo directory
cd dockerDemo

# 3. Deploy to Kubernetes
./scripts/deploy-k8s.sh

# 4. In a new terminal, port-forward
kubectl port-forward -n demo svc/service-a 5000:5000

# 5. Back in the first terminal, run tests
./scripts/test-k8s.sh
```

## Quick Test Commands

### Create a Session
```bash
curl -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "demo-user"}' | jq
```

### Test Inter-Service Communication
```bash
# Save the session_id from previous command
SESSION_ID="paste-session-id-here"

curl -X POST http://localhost:5000/api/process-data \
  -H "Content-Type: application/json" \
  -d "{\"session_id\": \"$SESSION_ID\", \"payload\": {\"test\": \"data\"}}" | jq
```

### View Pod Information
```bash
curl http://localhost:5000/api/pod-info | jq
```

## What to Explore Next

1. **Session Persistence**
   ```bash
   # Create a session and access it multiple times
   # Notice different pods handle requests but session remains consistent
   ```

2. **Load Balancing**
   ```bash
   # Make 20 requests and see distribution
   for i in {1..20}; do
     curl -s http://localhost:5000/api/pod-info | jq -r '.pod_name'
   done
   ```

3. **Pod Communication**
   ```bash
   # Docker: See container network
   docker network inspect dockerdemo_demo-network
   
   # K8s: Check service endpoints
   kubectl get endpoints -n demo
   ```

4. **Scale Services** (Kubernetes)
   ```bash
   kubectl scale deployment service-a -n demo --replicas=5
   kubectl get pods -n demo -w
   ```

## Cleanup

### Docker
```bash
docker-compose down -v
```

### Kubernetes
```bash
kubectl delete namespace demo
```

## Need Help?

- 📚 Full documentation: [README.md](README.md)
- 🧪 Detailed testing: [TESTING.md](TESTING.md)
- 🐛 Check logs:
  - Docker: `docker-compose logs -f`
  - K8s: `kubectl logs -n demo -l app=service-a -f`

## Common Issues

**"Connection refused"**
- Wait 15-20 seconds after deployment for services to fully start
- Check logs to ensure services are healthy

**"ImagePullBackOff" (Kubernetes)**
```bash
# Rebuild and reload images
docker build -t service-a:latest ./service-a
docker build -t service-b:latest ./service-b
minikube image load service-a:latest service-b:latest
# or
kind load docker-image service-a:latest service-b:latest
```

**"No LoadBalancer IP" (Kubernetes)**
- Use port-forward instead:
  ```bash
  kubectl port-forward -n demo svc/service-a 5000:5000
  ```

