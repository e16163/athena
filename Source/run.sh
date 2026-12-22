#!/bin/bash
set -e
swiftc -j 1 Shared/*.swift Tests/Test.swift -o test
./test
bash phone.sh
bash build.sh
