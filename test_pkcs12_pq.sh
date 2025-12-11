#!/bin/bash
# Test script to verify PKCS#12 functionality with post-quantum algorithms
#
# Author: Veselin Kolev <vlk@lcpe.uni-sofia.bg>
# Date: 2025-12-11

set -e

# Configuration
INSTALL_DIR="/home/vesso/apps/openssl/3/3.6.0"
OPENSSL_BIN="${INSTALL_DIR}/bin/openssl"
TEST_DIR=$(mktemp -d)
PASSWORD="testpass123"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Cleanup function
cleanup() {
    rm -rf "${TEST_DIR}"
}
trap cleanup EXIT

# Set library path
export LD_LIBRARY_PATH="${INSTALL_DIR}/lib64:${LD_LIBRARY_PATH}"
export PATH="${INSTALL_DIR}/bin:${PATH}"

echo "=========================================="
echo "PKCS#12 Post-Quantum Algorithm Test"
echo "=========================================="
echo ""
echo "Test directory: ${TEST_DIR}"
echo ""

# Test algorithms
ML_DSA_ALGS=("ML-DSA-44" "ML-DSA-65" "ML-DSA-87")
SLH_DSA_ALGS=("SLH-DSA-SHA2-128s" "SLH-DSA-SHA2-192s" "SLH-DSA-SHAKE-256s")

SUCCESS_COUNT=0
FAIL_COUNT=0

# Test function
test_pkcs12() {
    local alg=$1
    local test_name="${alg}"
    
    echo -e "${YELLOW}Testing ${test_name}...${NC}"
    
    # Generate key
    if ! "${OPENSSL_BIN}" genpkey -algorithm "${alg}" -out "${TEST_DIR}/${alg}_key.pem" >/dev/null 2>&1; then
        echo -e "${RED}✗${NC} ${test_name}: Key generation failed"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # Generate self-signed certificate
    if ! "${OPENSSL_BIN}" req -new -x509 -key "${TEST_DIR}/${alg}_key.pem" \
        -out "${TEST_DIR}/${alg}_cert.pem" -days 365 \
        -subj "/CN=Test ${alg} Certificate" >/dev/null 2>&1; then
        echo -e "${RED}✗${NC} ${test_name}: Certificate generation failed"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # Create PKCS#12 file
    if ! echo "${PASSWORD}" | "${OPENSSL_BIN}" pkcs12 -export \
        -inkey "${TEST_DIR}/${alg}_key.pem" \
        -in "${TEST_DIR}/${alg}_cert.pem" \
        -out "${TEST_DIR}/${alg}.p12" \
        -passout stdin >/dev/null 2>&1; then
        echo -e "${RED}✗${NC} ${test_name}: PKCS#12 creation failed"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # Verify PKCS#12 structure
    if ! echo "${PASSWORD}" | "${OPENSSL_BIN}" pkcs12 -in "${TEST_DIR}/${alg}.p12" \
        -noout -info -passin stdin >/dev/null 2>&1; then
        echo -e "${RED}✗${NC} ${test_name}: PKCS#12 verification failed"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # Extract certificate
    if ! echo "${PASSWORD}" | "${OPENSSL_BIN}" pkcs12 -in "${TEST_DIR}/${alg}.p12" \
        -clcerts -nokeys -passin stdin \
        -out "${TEST_DIR}/${alg}_extracted_cert.pem" >/dev/null 2>&1; then
        echo -e "${RED}✗${NC} ${test_name}: Certificate extraction failed"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # Verify extracted certificate signature algorithm
    local sig_alg=$("${OPENSSL_BIN}" x509 -in "${TEST_DIR}/${alg}_extracted_cert.pem" \
        -noout -text 2>/dev/null | grep "Signature Algorithm" | head -1)
    
    if ! echo "${sig_alg}" | grep -qi "${alg}"; then
        echo -e "${RED}✗${NC} ${test_name}: Signature algorithm mismatch (${sig_alg})"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # Extract private key
    if ! echo "${PASSWORD}" | "${OPENSSL_BIN}" pkcs12 -in "${TEST_DIR}/${alg}.p12" \
        -nocerts -nodes -passin stdin \
        -out "${TEST_DIR}/${alg}_extracted_key.pem" >/dev/null 2>&1; then
        echo -e "${RED}✗${NC} ${test_name}: Private key extraction failed"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # Verify extracted key algorithm (check first line which contains the algorithm name)
    local key_alg=$("${OPENSSL_BIN}" pkey -in "${TEST_DIR}/${alg}_extracted_key.pem" \
        -noout -text 2>/dev/null | head -1)
    
    if ! echo "${key_alg}" | grep -qi "${alg}"; then
        echo -e "${RED}✗${NC} ${test_name}: Key algorithm mismatch (${key_alg})"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # Verify key and certificate match
    local cert_pubkey="${TEST_DIR}/${alg}_cert_pubkey.pem"
    local key_pubkey="${TEST_DIR}/${alg}_key_pubkey.pem"
    
    "${OPENSSL_BIN}" x509 -in "${TEST_DIR}/${alg}_extracted_cert.pem" \
        -noout -pubkey > "${cert_pubkey}" 2>/dev/null
    "${OPENSSL_BIN}" pkey -in "${TEST_DIR}/${alg}_extracted_key.pem" \
        -pubout > "${key_pubkey}" 2>/dev/null
    
    if ! diff -q "${cert_pubkey}" "${key_pubkey}" >/dev/null 2>&1; then
        echo -e "${RED}✗${NC} ${test_name}: Key and certificate mismatch"
        ((FAIL_COUNT++))
        return 1
    fi
    
    echo -e "${GREEN}✓${NC} ${test_name}: All tests passed"
    ((SUCCESS_COUNT++))
    return 0
}

# Test ML-DSA algorithms
echo -e "${YELLOW}Testing ML-DSA algorithms...${NC}"
echo ""
for alg in "${ML_DSA_ALGS[@]}"; do
    test_pkcs12 "${alg}" || true  # Continue even if test fails
done
echo ""

# Test SLH-DSA algorithms
echo -e "${YELLOW}Testing SLH-DSA algorithms...${NC}"
echo ""
for alg in "${SLH_DSA_ALGS[@]}"; do
    test_pkcs12 "${alg}" || true  # Continue even if test fails
done
echo ""

# Summary
echo "=========================================="
echo "Test Summary"
echo "=========================================="
echo ""
echo -e "Successful tests: ${GREEN}${SUCCESS_COUNT}${NC}"
echo -e "Failed tests: ${RED}${FAIL_COUNT}${NC}"
echo ""

if [ ${FAIL_COUNT} -eq 0 ]; then
    echo -e "${GREEN}✓ PKCS#12 works correctly with all tested post-quantum algorithms!${NC}"
    exit 0
else
    echo -e "${RED}✗ Some tests failed${NC}"
    exit 1
fi

