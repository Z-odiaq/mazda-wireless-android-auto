#!/bin/sh
# Builds aabuf.so for the car (ARM soft-float, glibc 2.11) with clang and lld.
# The stubs only give the linker the library names and symbols; the car has the real ones.
set -e
cd "$(dirname "$0")"
CC="clang --target=arm-linux-gnueabi -march=armv7-a -marm -mfloat-abi=soft -O2 -fPIC -fno-unwind-tables -fno-asynchronous-unwind-tables -fno-stack-protector -ffreestanding -shared -nostdlib -fuse-ld=lld -Wl,--hash-style=sysv"
stub() { # library symbols...
  lib=$1; shift; : > stub.c
  for s in "$@"; do echo "void $s(void) {}" >> stub.c; done
  $CC -fno-builtin -w "-Wl,-soname,$lib" stub.c -o "stub_$lib"
}
stub libc.so.6 usleep open close rename snprintf write memcpy setsockopt __errno_location
stub libpthread.so.0 pthread_create pthread_join
stub libdl.so.2 dlsym
stub librt.so.1 clock_gettime
$CC -Wl,-soname,aabuf.so,--no-as-needed,-z,norelro aabuf.c stub_lib* -o aabuf.so
rm -f stub.c stub_lib*
