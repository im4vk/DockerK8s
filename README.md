# Docker & Kubernetes Microservices Demo

A comprehensive demo showcasing Docker containerization, Kubernetes orchestration, inter-service communication, session management, and pod-to-pod data exchange.

## 🎯 What This Demo Covers

- ✅ **Session Management** - Redis-based session storage shared across pods
- ✅ **Inter-Service Communication** - REST APIs between microservices
- ✅ **Container Networking** - Docker networks and K8s services
- ✅ **Pod-to-Pod Communication** - Kubernetes DNS-based service discovery
- ✅ **Load Balancing** - Distribution across multiple replicas
- ✅ **ConfigMaps & Secrets** - Configuration management
- ✅ **Persistent Storage** - Volume claims for Redis data
- ✅ **Health Checks** - Liveness and readiness probes

## 📐 Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Load Balancer                         │
└─────────────────────────────────────────────────────────┘
                          │
          ┌───────────────┴───────────────┐
          │                               │
┌─────────▼─────────┐         ┌──────────▼────────┐
│   Service A       │◄───────►│   Service B       │
│  (Flask/Python)   │         │  (Express/Node)   │
│  Port: 5000       │         │  Port: 3001       │
│  Replicas: 3      │         │  Replicas: 3      │
└─────────┬─────────┘         └───────────────────┘
          │
          │ Session Storage
          │
┌─────────▼─────────┐
│      Redis        │
│  (In-Memory DB)   │
│  Port: 6379       │
└───────────────────┘
```

### Service Responsibilities

**Service A (Python/Flask)**
- User session creation and management
- Session storage in Redis
- Calling Service B for data processing
- REST API endpoints for CRUD operations

**Service B (Node.js/Express)**
- Data processing and calculations
- Calling Service A to verify sessions
- Processing payloads from Service A
- Statistics and hash generation

**Redis**
- Centralized session storage
- Enables session sharing across multiple pods
- 1-hour TTL on sessions

## 🚀 Quick Start

### Prerequisites

**For Docker:**
- Docker Desktop or Docker Engine
- Docker Compose

**For Kubernetes:**
- kubectl
- minikube, kind, or any K8s cluster
- Docker (for building images)

### Option 1: Docker Compose (Easiest)

```bash
# Navigate to the demo directory
cd dockerDemo

# Deploy all services
./scripts/deploy-docker.sh

# Run tests
./scripts/test-docker.sh

# View logs
docker-compose logs -f

# Cleanup
docker-compose down
```

### Option 2: Kubernetes

```bash
# Navigate to the demo directory
cd dockerDemo

# Deploy to Kubernetes
./scripts/deploy-k8s.sh

# In a separate terminal, port-forward to access services
kubectl port-forward -n demo svc/service-a 5000:5000

# Run tests
./scripts/test-k8s.sh

# Cleanup
kubectl delete namespace demo
```

## 🧪 Testing

### Manual Testing

**Create a Session:**
```bash
curl -X POST http://localhost:5000/api/session/create \
  -H "Content-Type: application/json" \
  -d '{"username": "testuser"}'
```

**Get Session:**
```bash
curl http://localhost:5000/api/session/{SESSION_ID}
```

**Inter-Service Communication:**
```bash
curl -X POST http://localhost:5000/api/process-data \
  -H "Content-Type: application/json" \
  -d '{"session_id": "{SESSION_ID}", "payload": {"message": "Hello!", "value": 42}}'
```

**Verify Session from Service B:**
```bash
curl http://localhost:3001/api/verify-session/{SESSION_ID}
```

**Calculate Statistics:**
```bash
curl -X POST http://localhost:3001/api/calculate \
  -H "Content-Type: application/json" \
  -d '{"numbers": [1, 2, 3, 4, 5, 10, 20, 30]}'
```

### Automated Testing

```bash
# Docker tests
./scripts/test-docker.sh

# Kubernetes tests
./scripts/test-k8s.sh

# Load/stress testing
./scripts/stress-test.sh http://localhost:5000 100
```

## 📊 What the Tests Demonstrate

### 1. Session Persistence
- Sessions created on one pod are accessible from any other pod
- Redis acts as the shared state store
- Multiple requests to different pods retrieve the same session

### 2. Inter-Service Communication
- Service A calls Service B via HTTP
- Service B calls Service A to verify sessions
- Communication uses Kubernetes service DNS (`service-a:5000`)

### 3. Load Balancing
- Requests distributed across multiple pod replicas
- Each pod can handle requests independently
- Session data remains consistent due to Redis

### 4. Pod-to-Pod Data Exchange
- JSON payloads sent between services
- Data processed and returned with metadata
- Pod names and IPs included in responses

### 5. Health Checks
- Kubernetes probes ensure pod readiness
- Unhealthy pods automatically restarted
- Services route traffic only to healthy pods

## 🔍 Inspecting the Demo

### Docker Compose

```bash
# View running containers
docker-compose ps

# Check logs
docker-compose logs service-a
docker-compose logs service-b
docker-compose logs redis

# Execute commands in containers
docker-compose exec service-a sh
docker-compose exec redis redis-cli

# View networks
docker network ls
docker network inspect dockerdemo_demo-network
```

### Kubernetes

```bash
# View pods
kubectl get pods -n demo -o wide

# View services
kubectl get svc -n demo

# Check pod logs
kubectl logs -n demo -l app=service-a
kubectl logs -n demo -l app=service-b

# Describe pod
kubectl describe pod -n demo <pod-name>

# Execute commands in pod
kubectl exec -it -n demo <pod-name> -- sh

# View ConfigMap
kubectl get configmap app-config -n demo -o yaml

# Check Redis data
kubectl exec -it -n demo <redis-pod> -- redis-cli
# In redis-cli: KEYS session:*
```

## 🎓 Key Concepts Demonstrated

### 1. Container Networking
- **Docker**: Bridge network for container communication
- **Kubernetes**: Service-based networking with DNS

### 2. Service Discovery
- **Docker**: Service names as hostnames
- **Kubernetes**: DNS resolution (`service-name.namespace.svc.cluster.local`)

### 3. State Management
- Stateless application pods
- Stateful session storage in Redis
- Persistent volumes for data

### 4. Scalability
- Horizontal pod autoscaling ready
- Multiple replicas behind load balancer
- Session affinity not required (thanks to Redis)

### 5. Configuration Management
- Environment variables
- ConfigMaps for non-sensitive config
- Secrets for sensitive data

## 📁 Project Structure

```
dockerDemo/
├── service-a/                # Python/Flask service
│   ├── app.py
│   ├── requirements.txt
│   └── Dockerfile
├── service-b/                # Node.js/Express service
│   ├── app.js
│   ├── package.json
│   └── Dockerfile
├── k8s/                      # Kubernetes manifests
│   ├── namespace.yaml
│   ├── configmap.yaml
│   ├── secret.yaml
│   ├── redis-deployment.yaml
│   ├── redis-pvc.yaml
│   ├── service-a-deployment.yaml
│   └── service-b-deployment.yaml
├── scripts/                  # Deployment and test scripts
│   ├── deploy-docker.sh
│   ├── deploy-k8s.sh
│   ├── test-docker.sh
│   ├── test-k8s.sh
│   └── stress-test.sh
├── docker-compose.yml        # Docker Compose configuration
└── README.md                 # This file
```

## 🔧 Troubleshooting

### Docker Compose Issues

**Services won't start:**
```bash
docker-compose down -v
docker-compose build --no-cache
docker-compose up -d
```

**Connection refused:**
- Wait 10-15 seconds for services to initialize
- Check logs: `docker-compose logs`

### Kubernetes Issues

**Pods stuck in Pending:**
```bash
kubectl describe pod -n demo <pod-name>
# Check for resource constraints or PVC issues
```

**ImagePullBackOff:**
```bash
# Rebuild and reload images
docker build -t service-a:latest ./service-a
minikube image load service-a:latest
# or
kind load docker-image service-a:latest
```

**Can't access services:**
```bash
# Use port-forward
kubectl port-forward -n demo svc/service-a 5000:5000
```

## 🎯 Learning Exercises

1. **Scale Services:**
   ```bash
   kubectl scale deployment service-a -n demo --replicas=5
   ```

2. **Test Pod Failure:**
   ```bash
   kubectl delete pod -n demo <pod-name>
   # Watch it auto-restart
   kubectl get pods -n demo -w
   ```

3. **Monitor Resources:**
   ```bash
   kubectl top pods -n demo
   ```

4. **Add New Endpoint:**
   - Modify `service-a/app.py` or `service-b/app.js`
   - Rebuild and redeploy
   - Test new functionality

## 📚 API Reference

### Service A Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/health` | Health check |
| POST | `/api/session/create` | Create new session |
| GET | `/api/session/<id>` | Get session by ID |
| DELETE | `/api/session/<id>` | Delete session |
| GET | `/api/sessions` | List all sessions |
| POST | `/api/process-data` | Send data to Service B |
| GET | `/api/pod-info` | Get pod information |

### Service B Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/health` | Health check |
| POST | `/api/process` | Process data payload |
| GET | `/api/verify-session/<id>` | Verify session with Service A |
| POST | `/api/calculate` | Calculate statistics |
| GET | `/api/pod-info` | Get pod information |
| POST | `/api/send-to-service-a` | Send data to Service A |

## 🚀 Next Steps

- Add message queue (RabbitMQ/Kafka) for async communication
- Implement API Gateway (Kong/Ambassador)
- Add monitoring (Prometheus/Grafana)
- Implement distributed tracing (Jaeger)
- Add CI/CD pipeline
- Implement canary deployments
- Add Horizontal Pod Autoscaler

## 📝 License

This is a demo project for educational purposes.

## 🤝 Contributing

Feel free to extend this demo with additional features or improvements!

