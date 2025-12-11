#!/bin/bash
# Verification script to test if ML-DSA and SLH-DSA algorithms are available
# in the built OpenSSL
#
# Author: Veselin Kolev <vlk@lcpe.uni-sofia.bg>
# Date: 2025-12-10

set -e

# Configuration
INSTALL_DIR="/home/vesso/apps/openssl/3/3.6.0"
OPENSSL_BIN="${INSTALL_DIR}/bin/openssl"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "=========================================="
echo "Verifying Post-Quantum Algorithm Support"
echo "=========================================="
echo ""

# Check if OpenSSL binary exists
if [ ! -f "${OPENSSL_BIN}" ]; then
    echo -e "${RED}Error: OpenSSL binary not found: ${OPENSSL_BIN}${NC}"
    echo "Please run build_openssl_lto.sh first."
    exit 1
fi

# Set library path (OpenSSL installs to lib64 on 64-bit systems)
export LD_LIBRARY_PATH="${INSTALL_DIR}/lib64:${LD_LIBRARY_PATH}"

# Get OpenSSL version
echo -e "${GREEN}OpenSSL Version:${NC}"
"${OPENSSL_BIN}" version -a
echo ""

# List all signature algorithms
echo -e "${YELLOW}Checking for ML-DSA algorithms...${NC}"
ML_DSA_ALGS=$("${OPENSSL_BIN}" list -signature-algorithms 2>/dev/null | grep -i "ML-DSA" || true)

if [ -z "${ML_DSA_ALGS}" ]; then
    echo -e "${RED}ERROR: No ML-DSA algorithms found!${NC}"
    ML_DSA_FOUND=false
else
    echo -e "${GREEN}Found ML-DSA algorithms:${NC}"
    echo "${ML_DSA_ALGS}"
    ML_DSA_FOUND=true
fi
echo ""

echo -e "${YELLOW}Checking for SLH-DSA algorithms...${NC}"
SLH_DSA_ALGS=$("${OPENSSL_BIN}" list -signature-algorithms 2>/dev/null | grep -i "SLH-DSA" || true)

if [ -z "${SLH_DSA_ALGS}" ]; then
    echo -e "${RED}ERROR: No SLH-DSA algorithms found!${NC}"
    SLH_DSA_FOUND=false
else
    echo -e "${GREEN}Found SLH-DSA algorithms:${NC}"
    echo "${SLH_DSA_ALGS}"
    SLH_DSA_FOUND=true
fi
echo ""

# Expected algorithms from README.md
EXPECTED_ML_DSA=("ML-DSA-44" "ML-DSA-65" "ML-DSA-87")
EXPECTED_SLH_DSA=(
    "SLH-DSA-SHA2-128s" "SLH-DSA-SHA2-128f"
    "SLH-DSA-SHA2-192s" "SLH-DSA-SHA2-192f"
    "SLH-DSA-SHA2-256s" "SLH-DSA-SHA2-256f"
    "SLH-DSA-SHAKE-128s" "SLH-DSA-SHAKE-128f"
    "SLH-DSA-SHAKE-192s" "SLH-DSA-SHAKE-192f"
    "SLH-DSA-SHAKE-256s" "SLH-DSA-SHAKE-256f"
)

echo -e "${YELLOW}Verifying specific algorithms from README.md...${NC}"
echo ""

# Check ML-DSA algorithms
ML_DSA_MISSING=()
for alg in "${EXPECTED_ML_DSA[@]}"; do
    if echo "${ML_DSA_ALGS}" | grep -qi "${alg}"; then
        echo -e "${GREEN}✓${NC} ${alg} - Found"
    else
        echo -e "${RED}✗${NC} ${alg} - Missing"
        ML_DSA_MISSING+=("${alg}")
    fi
done
echo ""

# Check SLH-DSA algorithms
SLH_DSA_MISSING=()
for alg in "${EXPECTED_SLH_DSA[@]}"; do
    if echo "${SLH_DSA_ALGS}" | grep -qi "${alg}"; then
        echo -e "${GREEN}✓${NC} ${alg} - Found"
    else
        echo -e "${RED}✗${NC} ${alg} - Missing"
        SLH_DSA_MISSING+=("${alg}")
    fi
done
echo ""

# Test key generation for each algorithm
echo -e "${YELLOW}Testing key generation...${NC}"
TEST_DIR=$(mktemp -d)
trap "rm -rf ${TEST_DIR}" EXIT

KEYGEN_SUCCESS=true

# Test ML-DSA key generation
for alg in "${EXPECTED_ML_DSA[@]}"; do
    if echo "${ML_DSA_ALGS}" | grep -qi "${alg}"; then
        echo -n "Testing ${alg} key generation... "
        if "${OPENSSL_BIN}" genpkey -algorithm "${alg}" -out "${TEST_DIR}/test_${alg}.pem" 2>/dev/null; then
            echo -e "${GREEN}✓${NC}"
        else
            echo -e "${RED}✗${NC}"
            KEYGEN_SUCCESS=false
        fi
    fi
done

# Test SLH-DSA key generation (sample a few)
SLH_DSA_TEST_ALGS=("SLH-DSA-SHA2-128s" "SLH-DSA-SHA2-192s" "SLH-DSA-SHAKE-256s")
for alg in "${SLH_DSA_TEST_ALGS[@]}"; do
    if echo "${SLH_DSA_ALGS}" | grep -qi "${alg}"; then
        echo -n "Testing ${alg} key generation... "
        if "${OPENSSL_BIN}" genpkey -algorithm "${alg}" -out "${TEST_DIR}/test_${alg}.pem" 2>/dev/null; then
            echo -e "${GREEN}✓${NC}"
        else
            echo -e "${RED}✗${NC}"
            KEYGEN_SUCCESS=false
        fi
    fi
done

echo ""

# Summary
echo "=========================================="
echo "Verification Summary"
echo "=========================================="
echo ""

if [ "${ML_DSA_FOUND}" = true ] && [ "${SLH_DSA_FOUND}" = true ]; then
    echo -e "${GREEN}✓ Post-quantum algorithms are available${NC}"
    
    if [ ${#ML_DSA_MISSING[@]} -eq 0 ] && [ ${#SLH_DSA_MISSING[@]} -eq 0 ]; then
        echo -e "${GREEN}✓ All expected algorithms from README.md are present${NC}"
    else
        echo -e "${YELLOW}⚠ Some expected algorithms are missing:${NC}"
        [ ${#ML_DSA_MISSING[@]} -gt 0 ] && echo "  ML-DSA: ${ML_DSA_MISSING[*]}"
        [ ${#SLH_DSA_MISSING[@]} -gt 0 ] && echo "  SLH-DSA: ${SLH_DSA_MISSING[*]}"
    fi
    
    if [ "${KEYGEN_SUCCESS}" = true ]; then
        echo -e "${GREEN}✓ Key generation works for tested algorithms${NC}"
        echo ""
        echo -e "${GREEN}OpenSSL 3.6.0 successfully supports post-quantum algorithms!${NC}"
        exit 0
    else
        echo -e "${RED}✗ Key generation failed for some algorithms${NC}"
        exit 1
    fi
else
    echo -e "${RED}✗ Post-quantum algorithms are NOT available${NC}"
    [ "${ML_DSA_FOUND}" = false ] && echo -e "${RED}  - ML-DSA algorithms not found${NC}"
    [ "${SLH_DSA_FOUND}" = false ] && echo -e "${RED}  - SLH-DSA algorithms not found${NC}"
    exit 1
fi

