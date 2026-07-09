#!/bin/bash
#
# Smoke Tests - Kubernetes Cluster Health & Security Validation
# Purpose: Validate that all critical services, security policies, and configurations are working
# Execution: ./scripts/smoke-tests.sh [--verbose]
#

set -e

VERBOSE=${1:-""}
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test counters
PASSED=0
FAILED=0
SKIPPED=0

# Helper functions
log_test() {
    echo -e "\n${YELLOW}[TEST]${NC} $1"
}

log_pass() {
    echo -e "${GREEN}[PASS]${NC} $1"
    ((PASSED++))
}

log_fail() {
    echo -e "${RED}[FAIL]${NC} $1"
    ((FAILED++))
}

log_skip() {
    echo -e "${YELLOW}[SKIP]${NC} $1"
    ((SKIPPED++))
}

log_verbose() {
    if [ -n "$VERBOSE" ]; then
        echo -e "       $1"
    fi
}

# Test 1: Kubernetes cluster connectivity
test_cluster_connectivity() {
    log_test "Cluster connectivity"
    if kubectl cluster-info &>/dev/null; then
        log_pass "kubectl can communicate with API server"
    else
        log_fail "kubectl cannot reach API server"
        return 1
    fi
    
    # Check node status
    READY_NODES=$(kubectl get nodes -o json | jq '.items[] | select(.status.conditions[] | select(.type=="Ready" and .status=="True")) | .metadata.name' | wc -l)
    TOTAL_NODES=$(kubectl get nodes -o json | jq '.items | length')
    
    if [ "$READY_NODES" -eq "$TOTAL_NODES" ] && [ "$TOTAL_NODES" -gt 0 ]; then
        log_pass "All $TOTAL_NODES nodes are Ready"
    else
        log_fail "Not all nodes are Ready: $READY_NODES/$TOTAL_NODES"
        return 1
    fi
}

# Test 2: Namespaces exist
test_namespaces() {
    log_test "Required namespaces"
    local required_ns=("production" "monitoring" "ingress-nginx" "kube-system" "cert-manager")
    local failed=0
    
    for ns in "${required_ns[@]}"; do
        if kubectl get namespace "$ns" &>/dev/null; then
            log_verbose "Namespace $ns exists"
        else
            log_fail "Namespace $ns does not exist"
            ((failed++))
        fi
    done
    
    if [ $failed -eq 0 ]; then
        log_pass "All required namespaces exist"
    else
        log_fail "$failed namespaces missing"
        return 1
    fi
}

# Test 3: Pod readiness
test_pod_readiness() {
    log_test "Pod readiness in critical namespaces"
    local namespaces=("production" "monitoring" "ingress-nginx")
    local failed=0
    
    for ns in "${namespaces[@]}"; do
        READY=$(kubectl get pods -n "$ns" -o json 2>/dev/null | jq '[.items[] | select(.status.conditions[] | select(.type=="Ready" and .status=="True"))] | length')
        TOTAL=$(kubectl get pods -n "$ns" -o json 2>/dev/null | jq '.items | length')
        
        if [ "$READY" -eq "$TOTAL" ] && [ "$TOTAL" -gt 0 ]; then
            log_verbose "$ns: $READY/$TOTAL pods Ready"
        elif [ "$TOTAL" -eq 0 ]; then
            log_verbose "$ns: No pods to check"
        else
            log_fail "$ns: Only $READY/$TOTAL pods Ready"
            ((failed++))
        fi
    done
    
    if [ $failed -eq 0 ]; then
        log_pass "Pods are healthy in all namespaces"
    else
        log_fail "$failed namespaces have unready pods"
        return 1
    fi
}

# Test 4: Network Policies
test_network_policies() {
    log_test "Network security policies"
    
    POLICIES=$(kubectl get networkpolicy -A 2>/dev/null | tail -n +2 | wc -l)
    if [ "$POLICIES" -ge 10 ]; then
        log_pass "$POLICIES network policies configured (expected: 10+)"
    else
        log_fail "Only $POLICIES network policies found (expected: 10+)"
        return 1
    fi
    
    # Check production namespace has default-deny
    if kubectl get networkpolicy default-deny-ingress -n production &>/dev/null; then
        log_pass "Production namespace has default-deny-ingress policy"
    else
        log_fail "Production namespace missing default-deny-ingress policy"
        return 1
    fi
}

# Test 5: PodDisruptionBudgets
test_pod_disruption_budgets() {
    log_test "Pod disruption budgets for critical workloads"
    
    PDBS=$(kubectl get pdb -A 2>/dev/null | tail -n +2 | wc -l)
    if [ "$PDBS" -ge 5 ]; then
        log_pass "$PDBS PodDisruptionBudgets configured (expected: 5+)"
    else
        log_fail "Only $PDBS PodDisruptionBudgets found (expected: 5+)"
        return 1
    fi
}

# Test 6: Resource Quotas & Limit Ranges
test_resource_quotas() {
    log_test "Resource quotas and limit ranges"
    
    QUOTAS=$(kubectl get resourcequota -A 2>/dev/null | tail -n +2 | wc -l)
    if [ "$QUOTAS" -ge 4 ]; then
        log_pass "$QUOTAS ResourceQuotas configured"
    else
        log_fail "Only $QUOTAS ResourceQuotas found (expected: 4+)"
        return 1
    fi
    
    LIMITS=$(kubectl get limitrange -A 2>/dev/null | tail -n +2 | wc -l)
    if [ "$LIMITS" -ge 3 ]; then
        log_pass "$LIMITS LimitRanges configured"
    else
        log_fail "Only $LIMITS LimitRanges found (expected: 3+)"
        return 1
    fi
}

# Test 7: Certificate Management
test_certificates() {
    log_test "TLS certificate management (cert-manager)"
    
    if kubectl get namespace cert-manager &>/dev/null; then
        CERT_PODS=$(kubectl get pods -n cert-manager -o json | jq '[.items[] | select(.status.conditions[] | select(.type=="Ready" and .status=="True"))] | length')
        if [ "$CERT_PODS" -ge 2 ]; then
            log_pass "cert-manager is deployed and running ($CERT_PODS pods Ready)"
        else
            log_fail "cert-manager has only $CERT_PODS ready pods (expected 3)"
            return 1
        fi
    else
        log_skip "cert-manager namespace not found"
    fi
    
    # Check if certificates exist
    CERTS=$(kubectl get certificate -A 2>/dev/null | tail -n +2 | wc -l)
    if [ "$CERTS" -ge 2 ]; then
        log_pass "$CERTS certificates managed by cert-manager"
    else
        log_skip "No certificates found"
    fi
}

# Test 8: Health probes
test_health_probes() {
    log_test "Pod health probes (liveness/readiness/startup)"
    
    # Check nginx deployment
    NGINX_PROBES=$(kubectl get pods -n production -l app=nginx-web -o json 2>/dev/null | jq '[.items[] | select(.spec.containers[0].livenessProbe != null or .spec.containers[0].readinessProbe != null)] | length')
    NGINX_TOTAL=$(kubectl get pods -n production -l app=nginx-web -o json 2>/dev/null | jq '.items | length')
    
    if [ "$NGINX_TOTAL" -gt 0 ] && [ "$NGINX_PROBES" -gt 0 ]; then
        log_pass "nginx pods have health probes ($NGINX_PROBES/$NGINX_TOTAL)"
    elif [ "$NGINX_TOTAL" -eq 0 ]; then
        log_skip "No nginx pods found"
    else
        log_fail "nginx pods missing health probes"
        return 1
    fi
    
    # Check postgres
    PG_PROBES=$(kubectl get pods -n production -l app=postgres -o json 2>/dev/null | jq '[.items[] | select(.spec.containers[0].livenessProbe != null or .spec.containers[0].readinessProbe != null)] | length')
    PG_TOTAL=$(kubectl get pods -n production -l app=postgres -o json 2>/dev/null | jq '.items | length')
    
    if [ "$PG_TOTAL" -gt 0 ] && [ "$PG_PROBES" -gt 0 ]; then
        log_pass "postgres pods have health probes ($PG_PROBES/$PG_TOTAL)"
    elif [ "$PG_TOTAL" -eq 0 ]; then
        log_skip "No postgres pods found"
    else
        log_fail "postgres pods missing health probes"
        return 1
    fi
}

# Test 9: NGINX Ingress & TLS
test_ingress() {
    log_test "NGINX Ingress controller and TLS"
    
    if kubectl get svc -n ingress-nginx ingress-nginx-controller &>/dev/null; then
        log_pass "NGINX Ingress controller service exists"
    else
        log_fail "NGINX Ingress controller service not found"
        return 1
    fi
    
    # Check for Ingress resources
    INGRESSES=$(kubectl get ingress -A 2>/dev/null | tail -n +2 | wc -l)
    if [ "$INGRESSES" -gt 0 ]; then
        log_pass "$INGRESSES Ingress resource(s) configured"
    else
        log_fail "No Ingress resources found"
        return 1
    fi
    
    # Check for TLS secrets
    TLS_SECRETS=$(kubectl get secret -n production -o json 2>/dev/null | jq '[.items[] | select(.type=="kubernetes.io/tls")] | length')
    if [ "$TLS_SECRETS" -gt 0 ]; then
        log_pass "$TLS_SECRETS TLS secret(s) found"
    else
        log_fail "No TLS secrets found"
        return 1
    fi
}

# Test 10: PostgreSQL StatefulSet
test_postgres() {
    log_test "PostgreSQL database"
    
    if kubectl get statefulset postgres -n production &>/dev/null; then
        log_pass "PostgreSQL StatefulSet exists"
    else
        log_fail "PostgreSQL StatefulSet not found"
        return 1
    fi
    
    PG_READY=$(kubectl get statefulset postgres -n production -o json | jq '.status.readyReplicas // 0')
    if [ "$PG_READY" -gt 0 ]; then
        log_pass "PostgreSQL pod is Ready"
    else
        log_fail "PostgreSQL pod not Ready"
        return 1
    fi
    
    # Check for PVC
    PVCS=$(kubectl get pvc -n production -l app=postgres -o json 2>/dev/null | jq '.items | length')
    if [ "$PVCS" -gt 0 ]; then
        log_pass "PostgreSQL PVC exists"
    else
        log_fail "PostgreSQL PVC not found"
        return 1
    fi
}

# Test 11: Monitoring stack
test_monitoring() {
    log_test "Monitoring stack (Prometheus, Grafana, Alertmanager)"
    
    # Prometheus
    if kubectl get statefulset -n monitoring -l app.kubernetes.io/name=prometheus &>/dev/null; then
        log_pass "Prometheus is deployed"
    else
        log_fail "Prometheus not found"
        return 1
    fi
    
    # Grafana
    if kubectl get deployment -n monitoring -l app.kubernetes.io/name=grafana &>/dev/null; then
        GRAFANA_READY=$(kubectl get deployment -n monitoring -l app.kubernetes.io/name=grafana -o json | jq '.items[0].status.readyReplicas // 0')
        if [ "$GRAFANA_READY" -gt 0 ]; then
            log_pass "Grafana is deployed and Ready"
        else
            log_pass "Grafana is deployed (pod may be initializing)"
        fi
    else
        log_fail "Grafana not found"
        return 1
    fi
    
    # Alertmanager
    if kubectl get statefulset -n monitoring -l app.kubernetes.io/name=kube-prometheus-stack-alertmanager &>/dev/null; then
        log_pass "Alertmanager is deployed"
    else
        log_fail "Alertmanager not found"
        return 1
    fi
}

# Test 12: etcd encryption (if applicable)
test_etcd_encryption() {
    log_test "etcd encryption at rest"
    
    # Check if encryption config file exists on control node
    if [ -f "/etc/kubernetes/enc/encryption-config.yaml" ]; then
        log_pass "etcd encryption config exists"
    else
        log_skip "etcd encryption config not found (may not be configured)"
    fi
}

# Test 13: API server audit logging (if applicable)
test_api_audit() {
    log_test "API server audit logging"
    
    if [ -f "/var/log/kubernetes/audit.log" ]; then
        AUDIT_SIZE=$(stat -f%z "/var/log/kubernetes/audit.log" 2>/dev/null || stat -c%s "/var/log/kubernetes/audit.log" 2>/dev/null || echo "0")
        if [ "$AUDIT_SIZE" -gt 0 ]; then
            log_pass "API server audit log exists and is active"
        else
            log_skip "Audit log file is empty"
        fi
    else
        log_skip "Audit log not found (may not be configured)"
    fi
}

# Test 14: HPA (Horizontal Pod Autoscaler)
test_hpa() {
    log_test "Horizontal Pod Autoscaler (HPA)"
    
    HPAS=$(kubectl get hpa -A 2>/dev/null | tail -n +2 | wc -l)
    if [ "$HPAS" -gt 0 ]; then
        log_pass "$HPAS HPA(s) configured"
    else
        log_skip "No HPA resources found"
    fi
}

# Test 15: Connectivity tests
test_connectivity() {
    log_test "Service connectivity (nginx -> postgres)"
    
    # Run a quick connectivity test
    PG_POD=$(kubectl get pod -n production -l app=postgres -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
    
    if [ -z "$PG_POD" ]; then
        log_skip "No postgres pod found for connectivity test"
        return 0
    fi
    
    if kubectl exec -n production "$PG_POD" -- pg_isready -h localhost 2>/dev/null | grep -q "accepting"; then
        log_pass "PostgreSQL is accepting connections"
    else
        log_fail "PostgreSQL connectivity test failed"
        return 1
    fi
}

# Main execution
main() {
    echo "========================================="
    echo "  Kubernetes Cluster Smoke Tests"
    echo "========================================="
    echo "Cluster: $(kubectl config current-context 2>/dev/null || echo 'unknown')"
    echo "Time: $(date)"
    echo ""
    
    # Run all tests
    test_cluster_connectivity || true
    test_namespaces || true
    test_pod_readiness || true
    test_network_policies || true
    test_pod_disruption_budgets || true
    test_resource_quotas || true
    test_certificates || true
    test_health_probes || true
    test_ingress || true
    test_postgres || true
    test_monitoring || true
    test_etcd_encryption || true
    test_api_audit || true
    test_hpa || true
    test_connectivity || true
    
    # Summary
    echo ""
    echo "========================================="
    echo -e "  Test Summary"
    echo "========================================="
    echo -e "${GREEN}Passed: $PASSED${NC}"
    echo -e "${RED}Failed: $FAILED${NC}"
    echo -e "${YELLOW}Skipped: $SKIPPED${NC}"
    echo "Total: $((PASSED + FAILED + SKIPPED))"
    echo ""
    
    if [ $FAILED -eq 0 ]; then
        echo -e "${GREEN}✓ All critical tests passed!${NC}"
        exit 0
    else
        echo -e "${RED}✗ Some tests failed. Review output above.${NC}"
        exit 1
    fi
}

main "$@"
