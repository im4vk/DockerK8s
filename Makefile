.PHONY: help docker-deploy docker-test docker-logs docker-clean k8s-deploy k8s-test k8s-logs k8s-clean build

help:
	@echo "Docker & Kubernetes Microservices Demo"
	@echo ""
	@echo "Docker Compose Commands:"
	@echo "  make docker-deploy    - Deploy services with Docker Compose"
	@echo "  make docker-test      - Run Docker tests"
	@echo "  make docker-logs      - View Docker logs"
	@echo "  make docker-clean     - Stop and remove all containers"
	@echo ""
	@echo "Kubernetes Commands:"
	@echo "  make k8s-deploy       - Deploy to Kubernetes"
	@echo "  make k8s-test         - Run Kubernetes tests"
	@echo "  make k8s-logs         - View Kubernetes logs"
	@echo "  make k8s-clean        - Delete Kubernetes namespace"
	@echo "  make k8s-port-forward - Port forward Service A"
	@echo ""
	@echo "Other Commands:"
	@echo "  make build            - Build Docker images"
	@echo "  make stress-test      - Run load test"

# Docker Compose
docker-deploy:
	@echo "Deploying with Docker Compose..."
	docker-compose build
	docker-compose up -d
	@echo "Waiting for services to start..."
	@sleep 10
	docker-compose ps

docker-test:
	@./scripts/test-docker.sh

docker-logs:
	docker-compose logs -f

docker-clean:
	docker-compose down -v

# Kubernetes
k8s-deploy:
	@./scripts/deploy-k8s.sh

k8s-test:
	@./scripts/test-k8s.sh

k8s-logs:
	kubectl logs -n demo -l app=service-a --tail=50
	kubectl logs -n demo -l app=service-b --tail=50

k8s-clean:
	kubectl delete namespace demo

k8s-port-forward:
	@echo "Port forwarding Service A to localhost:5000"
	@echo "Press Ctrl+C to stop"
	kubectl port-forward -n demo svc/service-a 5000:5000

# Build
build:
	docker build -t service-a:latest ./service-a
	docker build -t service-b:latest ./service-b

# Testing
stress-test:
	@./scripts/stress-test.sh http://localhost:5000 100

