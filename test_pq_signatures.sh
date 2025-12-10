#!/bin/bash
# Test script for NIST Post-Quantum Digital Signature Algorithms
# ML-DSA and SLH-DSA
#
# Author: Veselin Kolev <vlk@lcpe.uni-sofia.bg>
# Date: 2025-12-10
#
# This script is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# This script is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.

set -e

OPENSSL="./openssl/apps/openssl"
TEST_DIR="./pq_test_results"
TEST_MESSAGE="Hello, Post-Quantum Cryptography!"

echo "=========================================="
echo "Testing NIST Post-Quantum Digital Signatures"
echo "=========================================="
echo ""

# Create test directory
mkdir -p "$TEST_DIR"

# Set library path for the built OpenSSL
export LD_LIBRARY_PATH="./openssl:$LD_LIBRARY_PATH"

echo "1. Testing ML-DSA-44 (Module-Lattice-Based Digital Signature Algorithm)"
echo "-------------------------------------------------------------------"

# Generate ML-DSA-44 key pair
echo "Generating ML-DSA-44 key pair..."
$OPENSSL genpkey -algorithm ML-DSA-44 -out "$TEST_DIR/mldsa44_private.pem" 2>/dev/null || \
$OPENSSL genpkey -algorithm MLDSA44 -out "$TEST_DIR/mldsa44_private.pem" 2>/dev/null

# Extract public key
echo "Extracting public key..."
$OPENSSL pkey -in "$TEST_DIR/mldsa44_private.pem" -pubout -out "$TEST_DIR/mldsa44_public.pem"

# Sign a message
echo "Signing message..."
echo "$TEST_MESSAGE" > "$TEST_DIR/message.txt"
$OPENSSL dgst -sign "$TEST_DIR/mldsa44_private.pem" -out "$TEST_DIR/mldsa44_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
$OPENSSL pkeyutl -sign -inkey "$TEST_DIR/mldsa44_private.pem" -in "$TEST_DIR/message.txt" -out "$TEST_DIR/mldsa44_signature.bin"

# Verify signature
echo "Verifying signature..."
if $OPENSSL dgst -verify "$TEST_DIR/mldsa44_public.pem" -signature "$TEST_DIR/mldsa44_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
   $OPENSSL pkeyutl -verify -pubin -inkey "$TEST_DIR/mldsa44_public.pem" -in "$TEST_DIR/message.txt" -sigfile "$TEST_DIR/mldsa44_signature.bin"; then
    echo "✓ ML-DSA-44 signature verification: SUCCESS"
else
    echo "✗ ML-DSA-44 signature verification: FAILED"
fi

echo ""
echo "2. Testing ML-DSA-65"
echo "-------------------------------------------------------------------"

# Generate ML-DSA-65 key pair
echo "Generating ML-DSA-65 key pair..."
$OPENSSL genpkey -algorithm ML-DSA-65 -out "$TEST_DIR/mldsa65_private.pem" 2>/dev/null || \
$OPENSSL genpkey -algorithm MLDSA65 -out "$TEST_DIR/mldsa65_private.pem" 2>/dev/null

# Extract public key
echo "Extracting public key..."
$OPENSSL pkey -in "$TEST_DIR/mldsa65_private.pem" -pubout -out "$TEST_DIR/mldsa65_public.pem"

# Sign a message
echo "Signing message..."
$OPENSSL dgst -sign "$TEST_DIR/mldsa65_private.pem" -out "$TEST_DIR/mldsa65_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
$OPENSSL pkeyutl -sign -inkey "$TEST_DIR/mldsa65_private.pem" -in "$TEST_DIR/message.txt" -out "$TEST_DIR/mldsa65_signature.bin"

# Verify signature
echo "Verifying signature..."
if $OPENSSL dgst -verify "$TEST_DIR/mldsa65_public.pem" -signature "$TEST_DIR/mldsa65_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
   $OPENSSL pkeyutl -verify -pubin -inkey "$TEST_DIR/mldsa65_public.pem" -in "$TEST_DIR/message.txt" -sigfile "$TEST_DIR/mldsa65_signature.bin"; then
    echo "✓ ML-DSA-65 signature verification: SUCCESS"
else
    echo "✗ ML-DSA-65 signature verification: FAILED"
fi

echo ""
echo "3. Testing ML-DSA-87"
echo "-------------------------------------------------------------------"

# Generate ML-DSA-87 key pair
echo "Generating ML-DSA-87 key pair..."
$OPENSSL genpkey -algorithm ML-DSA-87 -out "$TEST_DIR/mldsa87_private.pem" 2>/dev/null || \
$OPENSSL genpkey -algorithm MLDSA87 -out "$TEST_DIR/mldsa87_private.pem" 2>/dev/null

# Extract public key
echo "Extracting public key..."
$OPENSSL pkey -in "$TEST_DIR/mldsa87_private.pem" -pubout -out "$TEST_DIR/mldsa87_public.pem"

# Sign a message
echo "Signing message..."
$OPENSSL dgst -sign "$TEST_DIR/mldsa87_private.pem" -out "$TEST_DIR/mldsa87_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
$OPENSSL pkeyutl -sign -inkey "$TEST_DIR/mldsa87_private.pem" -in "$TEST_DIR/message.txt" -out "$TEST_DIR/mldsa87_signature.bin"

# Verify signature
echo "Verifying signature..."
if $OPENSSL dgst -verify "$TEST_DIR/mldsa87_public.pem" -signature "$TEST_DIR/mldsa87_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
   $OPENSSL pkeyutl -verify -pubin -inkey "$TEST_DIR/mldsa87_public.pem" -in "$TEST_DIR/message.txt" -sigfile "$TEST_DIR/mldsa87_signature.bin"; then
    echo "✓ ML-DSA-87 signature verification: SUCCESS"
else
    echo "✗ ML-DSA-87 signature verification: FAILED"
fi

echo ""
echo "4. Testing SLH-DSA-SHA2-128s (Stateless Hash-Based Digital Signature Algorithm)"
echo "-------------------------------------------------------------------"

# Generate SLH-DSA-SHA2-128s key pair
echo "Generating SLH-DSA-SHA2-128s key pair..."
$OPENSSL genpkey -algorithm SLH-DSA-SHA2-128s -out "$TEST_DIR/slhdsa128s_private.pem" 2>/dev/null || \
$OPENSSL genpkey -algorithm SLH-DSA-SHA2-128s -out "$TEST_DIR/slhdsa128s_private.pem" 2>/dev/null

# Extract public key
echo "Extracting public key..."
$OPENSSL pkey -in "$TEST_DIR/slhdsa128s_private.pem" -pubout -out "$TEST_DIR/slhdsa128s_public.pem"

# Sign a message
echo "Signing message..."
$OPENSSL dgst -sign "$TEST_DIR/slhdsa128s_private.pem" -out "$TEST_DIR/slhdsa128s_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
$OPENSSL pkeyutl -sign -inkey "$TEST_DIR/slhdsa128s_private.pem" -in "$TEST_DIR/message.txt" -out "$TEST_DIR/slhdsa128s_signature.bin"

# Verify signature
echo "Verifying signature..."
if $OPENSSL dgst -verify "$TEST_DIR/slhdsa128s_public.pem" -signature "$TEST_DIR/slhdsa128s_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
   $OPENSSL pkeyutl -verify -pubin -inkey "$TEST_DIR/slhdsa128s_public.pem" -in "$TEST_DIR/message.txt" -sigfile "$TEST_DIR/slhdsa128s_signature.bin"; then
    echo "✓ SLH-DSA-SHA2-128s signature verification: SUCCESS"
else
    echo "✗ SLH-DSA-SHA2-128s signature verification: FAILED"
fi

echo ""
echo "5. Testing SLH-DSA-SHA2-256f"
echo "-------------------------------------------------------------------"

# Generate SLH-DSA-SHA2-256f key pair
echo "Generating SLH-DSA-SHA2-256f key pair..."
$OPENSSL genpkey -algorithm SLH-DSA-SHA2-256f -out "$TEST_DIR/slhdsa256f_private.pem" 2>/dev/null || \
$OPENSSL genpkey -algorithm SLH-DSA-SHA2-256f -out "$TEST_DIR/slhdsa256f_private.pem" 2>/dev/null

# Extract public key
echo "Extracting public key..."
$OPENSSL pkey -in "$TEST_DIR/slhdsa256f_private.pem" -pubout -out "$TEST_DIR/slhdsa256f_public.pem"

# Sign a message
echo "Signing message..."
$OPENSSL dgst -sign "$TEST_DIR/slhdsa256f_private.pem" -out "$TEST_DIR/slhdsa256f_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
$OPENSSL pkeyutl -sign -inkey "$TEST_DIR/slhdsa256f_private.pem" -in "$TEST_DIR/message.txt" -out "$TEST_DIR/slhdsa256f_signature.bin"

# Verify signature
echo "Verifying signature..."
if $OPENSSL dgst -verify "$TEST_DIR/slhdsa256f_public.pem" -signature "$TEST_DIR/slhdsa256f_signature.bin" "$TEST_DIR/message.txt" 2>/dev/null || \
   $OPENSSL pkeyutl -verify -pubin -inkey "$TEST_DIR/slhdsa256f_public.pem" -in "$TEST_DIR/message.txt" -sigfile "$TEST_DIR/slhdsa256f_signature.bin"; then
    echo "✓ SLH-DSA-SHA2-256f signature verification: SUCCESS"
else
    echo "✗ SLH-DSA-SHA2-256f signature verification: FAILED"
fi

echo ""
echo "=========================================="
echo "Summary:"
echo "=========================================="
echo "All available post-quantum signature algorithms:"
$OPENSSL list -signature-algorithms | grep -E "ML-DSA|SLH-DSA"
echo ""
echo "Test results saved in: $TEST_DIR"
echo "=========================================="

