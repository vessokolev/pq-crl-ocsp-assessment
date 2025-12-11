#!/bin/bash
# Build script for OpenSSL 3.6.0 with optimized full LTO build
# Supports ML-DSA and SLH-DSA post-quantum algorithms
#
# Author: Veselin Kolev <vlk@lcpe.uni-sofia.bg>
# Date: 2025-12-10
#
# This script is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.

set -e

# Configuration
OPENSSL_SOURCE_DIR="/home/vesso/build/openssl-3.6.0"
BUILD_DIR="${OPENSSL_SOURCE_DIR}/build-lto"
INSTALL_DIR="/home/vesso/apps/openssl/3/3.6.0"
NUM_JOBS=2

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo "=========================================="
echo "OpenSSL 3.6.0 Optimized Build (Clang/LLD, No LTO)"
echo "=========================================="
echo ""
echo "Source directory: ${OPENSSL_SOURCE_DIR}"
echo "Build directory: ${BUILD_DIR}"
echo "Install directory: ${INSTALL_DIR}"
echo "Number of parallel jobs: ${NUM_JOBS}"
echo ""

# Check if source directory exists
if [ ! -d "${OPENSSL_SOURCE_DIR}" ]; then
    echo -e "${RED}Error: OpenSSL source directory not found: ${OPENSSL_SOURCE_DIR}${NC}"
    exit 1
fi

# Check for clang
if ! command -v clang &> /dev/null; then
    echo -e "${RED}Error: clang not found. Please install clang.${NC}"
    exit 1
fi

# Check for lld
if ! command -v ld.lld &> /dev/null; then
    echo -e "${RED}Error: lld not found. Please install lld.${NC}"
    exit 1
fi

# Get clang version
CLANG_VERSION=$(clang --version | head -n1)
echo -e "${GREEN}Using compiler: ${CLANG_VERSION}${NC}"

# Get lld version
LLD_VERSION=$(ld.lld --version | head -n1)
echo -e "${GREEN}Using linker: ${LLD_VERSION}${NC}"
echo ""

# Create build directory
echo -e "${YELLOW}Creating build directory...${NC}"
mkdir -p "${BUILD_DIR}"
cd "${BUILD_DIR}"

# Clean previous build if it exists
if [ -f "Makefile" ]; then
    echo -e "${YELLOW}Cleaning previous build...${NC}"
    make clean 2>/dev/null || true
fi

# Configure compiler and linker flags
export CC=clang
export CXX=clang++
export AR=llvm-ar
export RANLIB=llvm-ranlib
export NM=llvm-nm

# Optimization flags (LTO disabled for debugging)
# -O3 enables maximum optimization
# -march=native optimizes for the current CPU
# -fuse-ld=lld uses lld as the linker
export CFLAGS="-O3 -march=native -fuse-ld=lld"
export CXXFLAGS="-O3 -march=native -fuse-ld=lld"
export LDFLAGS="-fuse-ld=lld"

# Additional optimization flags
# Note: -ffunction-sections/-fdata-sections with --gc-sections can be too aggressive
# and cause linking issues, so we disable them for now
# -fvisibility=hidden reduces symbol table size
export CFLAGS="${CFLAGS}"
export CXXFLAGS="${CXXFLAGS}"
export LDFLAGS="${LDFLAGS}"

echo -e "${GREEN}Compiler flags: ${CFLAGS}${NC}"
echo -e "${GREEN}Linker flags: ${LDFLAGS}${NC}"
echo ""

# Configure OpenSSL
# Note: ML-DSA and SLH-DSA are enabled by default in OpenSSL 3.6.0
# We explicitly ensure they are NOT disabled
echo -e "${YELLOW}Configuring OpenSSL...${NC}"
"${OPENSSL_SOURCE_DIR}/Configure" \
    --prefix="${INSTALL_DIR}" \
    --openssldir="${INSTALL_DIR}/ssl" \
    shared \
    no-ssl3 \
    no-ssl3-method \
    no-weak-ssl-ciphers \
    no-fuzz-afl \
    no-fuzz-libfuzzer \
    no-external-tests \
    enable-tls1_3 \
    enable-ec_nistp_64_gcc_128 \
    -DOPENSSL_USE_NODELETE \
    -DOPENSSL_PIC \
    ${OPENSSL_EXTRA_FLAGS}

# Verify ML-DSA and SLH-DSA are not disabled
if grep -q "no-ml-dsa\|no-slh-dsa" configdata.pm 2>/dev/null; then
    echo -e "${RED}Warning: ML-DSA or SLH-DSA might be disabled!${NC}"
    echo "Checking configdata.pm..."
    grep -E "ml-dsa|slh-dsa" configdata.pm || true
fi

echo ""
echo -e "${GREEN}Configuration complete!${NC}"
echo ""

# Build OpenSSL
echo -e "${YELLOW}Building OpenSSL (this may take a while with LTO)...${NC}"
make -j${NUM_JOBS}

echo ""
echo -e "${GREEN}Build complete!${NC}"
echo ""

# Test the build
echo -e "${YELLOW}Running tests...${NC}"
make test

echo ""
echo -e "${GREEN}All tests passed!${NC}"
echo ""

# Install OpenSSL
echo -e "${YELLOW}Installing OpenSSL...${NC}"
make install

echo ""
echo -e "${GREEN}=========================================="
echo "Build and installation complete!"
echo "==========================================${NC}"
echo ""
echo "OpenSSL has been installed to: ${INSTALL_DIR}"
echo ""
echo "To use this OpenSSL build:"
echo "  export PATH=\"${INSTALL_DIR}/bin:\$PATH\""
echo "  export LD_LIBRARY_PATH=\"${INSTALL_DIR}/lib:\$LD_LIBRARY_PATH\""
echo ""
echo "To verify PQ algorithms are available:"
echo "  ${INSTALL_DIR}/bin/openssl list -signature-algorithms | grep -E 'ML-DSA|SLH-DSA'"
echo ""

