#!/bin/bash
set -e
. setdevkitpath.sh

if [[ "$BUILD_IOS" != "1" ]]; then

unset AR AS CC CXX LD OBJCOPY RANLIB STRIP CPPFLAGS LDFLAGS
git clone https://github.com/termux/termux-elf-cleaner || true
cd termux-elf-cleaner
mkdir build
cd build
export CFLAGS=-D__ANDROID_API__=${API}
cmake ..
make -j4
unset CFLAGS
cd ../..

findexec() { find $1 -type f -name "*" -not -name "*.o" -exec sh -c '
    case "$(head -n 1 "$1")" in
      ?ELF*) exit 0;;
      MZ*) exit 0;;
      #!*/ocamlrun*)exit0;;
    esac
exit 1
' sh {} \; -print
}

findexec jreout | xargs -- ./termux-elf-cleaner/build/termux-elf-cleaner
findexec jdkout | xargs -- ./termux-elf-cleaner/build/termux-elf-cleaner

else
  # Rebuild jreout with stripped modules for Minecraft/Fabric/Forge on iOS
  if [[ -d "jdkout/jmods" ]]; then
    rm -rf jreout
    $(/usr/libexec/java_home -v $TARGET_VERSION)/bin/jlink \
      --module-path jdkout/jmods \
      --add-modules java.base,java.compiler,java.datatransfer,java.desktop,java.instrument,java.logging,java.management,java.naming,java.net.http,java.prefs,java.rmi,java.scripting,java.security.jgss,java.security.sasl,java.sql,java.xml,jdk.charsets,jdk.crypto.ec,jdk.httpserver,jdk.jfr,jdk.management,jdk.naming.dns,jdk.unsupported,jdk.zipfs \
      --strip-debug \
      --no-man-pages \
      --no-header-files \
      --compress=zip-6 \
      --output jreout
  fi
fi

cp -rv jre_override/lib/* jreout/lib/ || true

# Enforce Server JIT mode in jvm.cfg
if [[ -f "jreout/lib/jvm.cfg" ]]; then
  printf -- "-server KNOWN\n-client IGNORE\n" > jreout/lib/jvm.cfg
fi

# Prevent entropy stalls during Mojang/Microsoft auth and Netty networking
if [[ -f "jreout/conf/security/java.security" ]]; then
  echo "securerandom.source=file:/dev/urandom" >> jreout/conf/security/java.security
fi

cd jreout

# Strip in place all .so files thanks to the ndk (Android) or re-sign .dylib files (iOS)
if [[ "$BUILD_IOS" != "1" ]]; then
  find ./ -name '*.so' -execdir ${TOOLCHAIN}/bin/llvm-strip {} \;
else
  find ./ -name '*.dylib' -exec ldid -S {} \;
fi

tar cJf ../jre${TARGET_VERSION}-${TARGET_OS}-${TARGET_SHORT}-`date +%Y%m%d`-${JDK_DEBUG_LEVEL}.tar.xz .

cd ../jdkout
tar cJf ../jdk${TARGET_VERSION}-${TARGET_OS}-${TARGET_SHORT}-`date +%Y%m%d`-${JDK_DEBUG_LEVEL}.tar.xz .

# Remove jreout and jdkout
cd ..
rm -rf jreout jdkout
