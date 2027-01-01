#!/bin/sh
# frontends/framebuffer/dos/build.sh: NetSurf for MS-DOS (DJGPP, 32-bit
# DPMI), for vmdos (github.com/jasonbrianhall/vmdos), into
# build-dos/NETSURF.ZIP. See README in this folder.
#
#   frontends/framebuffer/dos/build.sh [work-dir]     (default: build-dos)
#
# It fetches and builds, at the versions pinned below:
#   DJGPP        gcc 12.2 cross compiler (andrewwutw/build-djgpp), unless
#                i586-pc-msdosdjgpp-gcc is already on PATH
#   vmdos        its socket layer on vmdos's own TCP (third_party/openssh/
#                dos-sock.c), OpenSSL's DOS glue and build script
#                (third_party/openssl, tools/build-openssl.sh), curl's
#                DOS settings (third_party/curl/curl_config.h)
#   Watt-32      socket headers only; none of its code is linked
#   OpenSSL, curl, zlib, libpng, libjpeg-turbo, expat
#   SDL3         with its MS-DOS port, from warpnes's msdos/ folder
#   libnsfb      this fork's (LIBNSFB_REPO), with the SDL3 surface
#   NetSurf's other libraries (wapcaplet, parserutils, hubbub, dom, css,
#                nsutils, nsbmp, nsgif, svgtiny, utf8proc, nslog, nspsl)
#                and nsgenbind, from github.com/netsurf-browser
# Needs: git, make, cmake, perl, python3, flex, bison, gperf, pkg-config,
# a host gcc with -m32 (gcc-multilib), curl or wget, zip; upx if present.
set -e

ns=$(cd "$(dirname "$0")/../../.." && pwd)
here=$ns/frontends/framebuffer/dos
W=$(mkdir -p "${1:-$ns/build-dos}" && cd "${1:-$ns/build-dos}" && pwd)
S=$W/src		# sources
P=$W/dos		# the DOS libraries and headers (PREFIX)
H=$W/host		# host tools (nsgenbind)
B=$W/bin		# the compiler wrapper
jobs=$(nproc 2>/dev/null || echo 4)

# --- versions ---
DJGPP_URL=https://github.com/andrewwutw/build-djgpp/releases/download/v3.4/djgpp-linux64-gcc1220.tar.bz2
VMDOS_REPO=${VMDOS_REPO:-https://github.com/jasonbrianhall/vmdos}
VMDOS_REF=${VMDOS_REF:-main}
WARPNES_REPO=${WARPNES_REPO:-https://github.com/jasonbrianhall/warpnes}
WARPNES_REF=${WARPNES_REF:-main}
LIBNSFB_REPO=${LIBNSFB_REPO:-https://github.com/jasonbrianhall/libnsfb}
LIBNSFB_REF=${LIBNSFB_REF:-master}
watt_rev=3cf6f4e504b46bea2302b8d88b5ff2431396ddc9	# as vmdos's tools
openssl_tag=openssl-3.6.5				# as vmdos's tools
curl_tag=curl-8_23_0					# as vmdos's tools
zlib_tag=v1.3.1
libpng_tag=v1.6.53
libjpeg_tag=3.1.3
expat_tag=R_2_7_3
NSGH=https://github.com/netsurf-browser
ns_libs="buildsystem:305fc785dccabf328257cc0ba8e62f23018121c5
libwapcaplet:90e4fb084c503cd29e84bf8d1c6a293510996d21
libparserutils:8a4f191d0dc717fadf9939a8bffb301f5663fa04
libhubbub:d6eca9e7a53eb02847e0d8ecdead8d463099b451
libdom:396e9a625a2bb80c0d75b455ee902800d4bf5f13
libcss:1296b93d349710287a01cd7c64f1c9cd27c2de07
libnsutils:fe27b19ca96cd2c20e90650b02bbdac96631527c
libnsbmp:9216e8b0dc4fd331560792993135a31f1c1d6f4e
libnsgif:d8f4af64ec78720ab122edcd5519cab5fda17ae0
libsvgtiny:26cd77b833a36ce270c06647a8e9d47f5ff74d54
libutf8proc:0d22740b0de2636307cb95c928b244263ed17caa
libnslog:ba417c9eb95c21638488b8625ad4e5b826a014e5
libnspsl:0a190eb3008f90f40dd0e7557c4c10b7b3b5d745
nsgenbind:6a10ae58389d19200bc9acb705d6fd57ace048cc"

say() { echo "== build-dos: $*"; }

# git_at DIR URL REV: a checkout of URL at REV (a tag, branch or commit)
git_at() {
	if [ ! -d "$1/.git" ]; then
		git -c advice.detachedHead=false clone -q "$2" "$1"
	fi
	# fetched each time, so a branch (main, master) is its newest commit,
	# not whatever an earlier build (or the Actions cache) left here
	if git -C "$1" fetch -q origin "$3" 2>/dev/null; then
		git -C "$1" -c advice.detachedHead=false checkout -q FETCH_HEAD
	else
		git -C "$1" -c advice.detachedHead=false checkout -q "$3"
	fi
}
# tag_at DIR URL TAG: a shallow checkout of one tag or branch
tag_at() {
	[ -d "$1/.git" ] ||
	    git -c advice.detachedHead=false clone -q --depth 1 --branch "$3" "$2" "$1"
}

mkdir -p "$S" "$P/lib/pkgconfig" "$P/include" "$H" "$B"

# --- DJGPP ---
if ! command -v i586-pc-msdosdjgpp-gcc > /dev/null; then
	if [ ! -x "$W/djgpp/bin/i586-pc-msdosdjgpp-gcc" ]; then
		say "DJGPP"
		curl -sSfL "$DJGPP_URL" -o "$W/djgpp.tar.bz2" ||
		    wget -q -O "$W/djgpp.tar.bz2" "$DJGPP_URL"
		tar -xjf "$W/djgpp.tar.bz2" -C "$W"
		rm -f "$W/djgpp.tar.bz2"
	fi
	PATH=$W/djgpp/bin:$PATH
fi
DJ=$(dirname "$(command -v i586-pc-msdosdjgpp-gcc)")
DJINC=$DJ/../i586-pc-msdosdjgpp/sys-include
X=i586-pc-msdosdjgpp-
export PATH

# --- sources ---
say "sources"
git_at "$S/vmdos" "$VMDOS_REPO" "$VMDOS_REF"
git_at "$S/warpnes" "$WARPNES_REPO" "$WARPNES_REF"
git_at "$S/Watt-32" https://github.com/gvanem/Watt-32 $watt_rev
tag_at "$S/openssl" https://github.com/openssl/openssl $openssl_tag
tag_at "$S/curl" https://github.com/curl/curl $curl_tag
tag_at "$S/zlib" https://github.com/madler/zlib $zlib_tag
tag_at "$S/libpng" https://github.com/pnggroup/libpng $libpng_tag
tag_at "$S/libjpeg-turbo" https://github.com/libjpeg-turbo/libjpeg-turbo $libjpeg_tag
tag_at "$S/expat" https://github.com/libexpat/libexpat $expat_tag
for l in $ns_libs; do
	git_at "$S/${l%%:*}" "$NSGH/${l%%:*}" "${l#*:}"
done
git_at "$S/libnsfb" "$LIBNSFB_REPO" "$LIBNSFB_REF"
V=$S/vmdos/third_party

# --- the compiler for NetSurf's libraries and NetSurf ---
# They ask for -std=c99, under which DJGPP's headers hide POSIX (struct
# timeval, EINTR ...): gnu99 instead, and no -Werror. DJGPP's time() and
# gettimeofday() go wrong under vmdos (vmdos's third_party/openssl/
# dos-time.h): every file gets dos-time.h, the DOS clock (ossl-dos.c).
cat > "$B/${X}gcc" <<EOF
#!/bin/sh
n=\$#; i=0
while [ \$i -lt \$n ]; do a=\$1; shift; i=\$((i+1))
	case "\$a" in -std=c99) a=-std=gnu99;; -std=c11) a=-std=gnu11;; -Werror) continue;; esac
	set -- "\$@" "\$a"
done
exec "$DJ/${X}gcc" -include "$V/openssl/dos-time.h" "\$@"
EOF
chmod +x "$B/${X}gcc"
for t in ar ranlib g++ ld nm strip objcopy; do ln -sf "$DJ/$X$t" "$B/$X$t"; done
export PKG_CONFIG_PATH=$P/lib/pkgconfig PKG_CONFIG_LIBDIR=$P/lib/pkgconfig

# --- Watt-32's headers, with DJGPP's errno list (as vmdos's tools) ---
if [ ! -f "$P/include/watt/sys/djgpp.err" ]; then
	say "Watt-32 headers"
	python3 "$V/openssh/djstrerr.py" "$DJINC/errno.h" > "$W/djstrerr.h"
	gcc -m32 -w -DWATT32_DJGPP_MINGW --include "$DJINC/errno.h" -D_ERRNO_H -D_BITS_ERRNO_H \
	    --include "$DJINC/sys/version.h" -include "$W/djstrerr.h" -idirafter "$S/Watt-32/inc" \
	    -o "$W/dj_err" "$S/Watt-32/util/errnos.c"
	(cd "$S/Watt-32/src" && sh configur.sh djgpp > /dev/null && "$W/dj_err" -e > ../inc/sys/djgpp.err)
	rm -rf "$P/include/watt"
	cp -r "$S/Watt-32/inc" "$P/include/watt"
fi
WATT="-I$P/include/watt -DWATT32 -DWATT32_NO_OLDIES"

# --- OpenSSL: vmdos's own build of it (libraries only) ---
if [ ! -f "$P/lib/libssl.a" ]; then
	say "OpenSSL"
	OPENSSL_PREFIX=$P NO_EXE=1 OPENSSLSRC=$S/openssl WATTSRC=$S/Watt-32 \
	    sh "$S/vmdos/tools/build-openssl.sh"
fi

# --- zlib ---
if [ ! -f "$P/lib/libz.a" ]; then
	say "zlib"
	(cd "$S/zlib" && CHOST=i586-pc-msdosdjgpp CC=$DJ/${X}gcc AR=$DJ/${X}ar RANLIB=$DJ/${X}ranlib \
	    CFLAGS="-O2 -march=i586" ./configure --static --prefix="$P" > /dev/null &&
	    make -j"$jobs" libz.a > /dev/null && make install > /dev/null)
fi

# --- libpng, libjpeg-turbo, expat (cmake; with the wrapper above: gnu99) ---
cat > "$W/djgpp.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR i586)
set(CMAKE_C_COMPILER $B/${X}gcc)
set(CMAKE_AR $DJ/${X}ar CACHE FILEPATH "")
set(CMAKE_RANLIB $DJ/${X}ranlib CACHE FILEPATH "")
set(CMAKE_FIND_ROOT_PATH $P)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
EOF
cm() {	# cm NAME SRC options...: configure, build and install with cmake
	n=$1; src=$2; shift 2
	say "$n"
	rm -rf "$W/cmake-$n"
	cmake -S "$src" -B "$W/cmake-$n" -DCMAKE_TOOLCHAIN_FILE="$W/djgpp.cmake" \
	    -DCMAKE_INSTALL_PREFIX="$P" -DCMAKE_BUILD_TYPE=Release "$@" > "$W/cmake-$n.log" 2>&1 &&
	cmake --build "$W/cmake-$n" -j"$jobs" >> "$W/cmake-$n.log" 2>&1 &&
	cmake --install "$W/cmake-$n" >> "$W/cmake-$n.log" 2>&1 ||
	    { tail -30 "$W/cmake-$n.log"; exit 1; }
}
if [ ! -f "$P/lib/libpng16.a" ]; then
	cm libpng "$S/libpng" -DPNG_SHARED=OFF -DPNG_TESTS=OFF -DPNG_TOOLS=OFF -DZLIB_ROOT="$P"
	# its static library is called liblibpng16_static.a here; pkg-config says -lpng16
	[ -f "$P/lib/libpng16.a" ] || cp "$P/lib/liblibpng16_static.a" "$P/lib/libpng16.a"
fi
[ -f "$P/lib/libjpeg.a" ] ||
	cm libjpeg "$S/libjpeg-turbo" -DENABLE_SHARED=OFF -DWITH_SIMD=OFF \
	    -DWITH_TURBOJPEG=OFF -DWITH_TOOLS=OFF -DWITH_TESTS=OFF
# expat's hash salt: DOS has none of the entropy sources it knows
[ -f "$P/lib/libexpat.a" ] ||
	cm expat "$S/expat/expat" -DEXPAT_SHARED_LIBS=OFF -DEXPAT_BUILD_TOOLS=OFF \
	    -DEXPAT_BUILD_EXAMPLES=OFF -DEXPAT_BUILD_TESTS=OFF -DEXPAT_BUILD_DOCS=OFF \
	    -DCMAKE_C_FLAGS=-DXML_POOR_ENTROPY

# --- libcurl: with OpenSSL, on vmdos's socket layer ---
if [ ! -f "$P/lib/libcurl.a" ]; then
	say "libcurl"
	C=$S/curl
	mkdir -p "$W/curl/o"
	# vmdos's settings for CURL.EXE, with OpenSSL for mbedTLS, and zlib
	sed -e 's/^#define USE_MBEDTLS 1/#define USE_OPENSSL 1\n#define HAVE_LIBZ 1\n#define HAVE_ZLIB_H 1/' \
	    -e '/HAVE_MBEDTLS_DES_CRYPT_ECB/d' "$V/curl/curl_config.h" > "$W/curl/curl_config.h"
	lib_c=$(printf 'include Makefile.inc\nall:\n\t@echo $(CSOURCES)\n' | make -s -C "$C/lib" -f -)
	CCF="-O2 -march=i586 -include $V/openssl/dos-time.h -I$C/include -I$W/curl -I$C/lib -I$P/include
	     -I$V/wget/dos -I$V/openssh $WATT -DHAVE_CONFIG_H -DCURL_STATICLIB -DBUILDING_LIBCURL"
	for f in $lib_c; do
		mkdir -p "$W/curl/o/$(dirname "$f")"
		$DJ/${X}gcc $CCF -c "$C/lib/$f" -o "$W/curl/o/${f%.c}.o"
	done
	rm -f "$P/lib/libcurl.a"
	$DJ/${X}ar rcs "$P/lib/libcurl.a" $(find "$W/curl/o" -name '*.o')
	mkdir -p "$P/include/curl"
	cp "$C"/include/curl/*.h "$P/include/curl/"
fi

# --- SDL3, with its MS-DOS port (warpnes's msdos/ folder) ---
if [ ! -f "$P/lib/libSDL3.a" ]; then
	say "SDL3"
	make -C "$S/warpnes/msdos" -j"$jobs" sdl3 CROSS=$X > "$W/sdl3.log" 2>&1 ||
	    { tail -20 "$W/sdl3.log"; exit 1; }
	cp "$S/warpnes/msdos/build/libSDL3.a" "$P/lib/"
	rm -rf "$P/include/SDL3"
	cp -r "$S/warpnes/msdos/SDL3/include/SDL3" "$P/include/"
fi
cat > "$P/lib/pkgconfig/sdl3.pc" <<EOF
prefix=$P
Name: sdl3
Description: SDL3 for MS-DOS (warpnes msdos/)
Version: 3.5.0
Libs: -L\${prefix}/lib -lSDL3
Cflags: -I\${prefix}/include
EOF

# --- NetSurf's libraries ---
PATH=$B:$H/bin:$PATH
NSB="HOST=i586-pc-msdosdjgpp PREFIX=$P NSSHARED=$P/share/netsurf-buildsystem Q="
say "buildsystem, nsgenbind"
make -C "$S/buildsystem" install PREFIX="$P" > /dev/null
make -C "$S/nsgenbind" install PREFIX="$H" NSSHARED="$P/share/netsurf-buildsystem" > "$W/nsgenbind.log" 2>&1 ||
    { tail -20 "$W/nsgenbind.log"; exit 1; }
# libcss: a cast that int32_t being long (DJGPP) breaks
if ! git -C "$S/libcss" log -1 --format=%s | grep -q "css_fixed before"; then
	git -C "$S/libcss" -c user.name=build -c user.email=build@localhost am -q "$here/libcss-cast.patch"
fi
for l in libwapcaplet libparserutils libhubbub libdom libcss libnsutils libnsbmp libnsgif \
	 libsvgtiny libutf8proc libnslog libnspsl libnsfb; do
	say "$l"
	opts=
	[ $l = libparserutils ] && export CFLAGS=-DWITHOUT_ICONV_FILTER	# no iconv on DOS
	make -C "$S/$l" install $NSB > "$W/$l.log" 2>&1 || { tail -20 "$W/$l.log"; exit 1; }
	unset CFLAGS
done
grep -q sdl3 "$S/libnsfb/src/surface/Makefile" ||
    { echo "build-dos: $LIBNSFB_REPO has no SDL3 surface (apply its MS-DOS patch)" >&2; exit 1; }

# --- the DOS glue: vmdos's socket layer and clock, NetSurf's iconv
#     (on libparserutils, so after NetSurf's libraries) ---
say "DOS glue"
GF="-O2 -march=i586 -Wall $WATT -I$V/wget/dos -I$V/openssh -I$P/include -I$here"
$DJ/${X}gcc $GF -c "$V/openssl/ossl-dos.c" -o "$W/ossl-dos.o"
$DJ/${X}gcc $GF -c "$V/openssh/dos-sock.c" -o "$W/dos-sock.o"
$DJ/${X}gcc $GF -c "$here/netsurf-dos.c" -o "$W/netsurf-dos.o"
rm -f "$P/lib/libnetsurfdos.a"
$DJ/${X}ar rcs "$P/lib/libnetsurfdos.a" "$W/ossl-dos.o" "$W/dos-sock.o" "$W/netsurf-dos.o"
cp "$here/iconv.h" "$P/include/"
# NetSurf links curl through pkg-config: the glue goes after it
cat > "$P/lib/pkgconfig/libcurl.pc" <<EOF
prefix=$P
Name: libcurl
Description: curl for MS-DOS (OpenSSL, vmdos's sockets)
Version: 8.23.0
Libs: -L\${prefix}/lib -lcurl -lssl -lcrypto -lz -lnetsurfdos -lparserutils
Cflags: -I\${prefix}/include -DCURL_STATICLIB
EOF

# --- NetSurf ---
say "NetSurf"
if [ -f "$ns/Makefile.config" ] && ! cmp -s "$ns/Makefile.config" "$here/msdos.mk"; then
	echo "build-dos: $ns/Makefile.config is yours; move it away (this build uses $here/msdos.mk)" >&2
	exit 1
fi
cp "$here/msdos.mk" "$ns/Makefile.config"
make -C "$ns" TARGET=framebuffer $NSB CC=${X}gcc -j"$jobs" > "$W/netsurf.log" 2>&1 ||
    { grep -E " error:|Error [0-9]|No such file" "$W/netsurf.log" | head -30; tail -15 "$W/netsurf.log"; exit 1; }

# --- the package: NETSURF.EXE and its files ---
say "package"
rm -rf "$W/inst" "$W/NETSURF"
make -C "$ns" TARGET=framebuffer $NSB CC=${X}gcc install DESTDIR="$W/inst" > "$W/install.log" 2>&1 ||
    { tail -20 "$W/install.log"; exit 1; }
mkdir -p "$W/NETSURF"
cp -L "$W/inst$P"/share/netsurf/* "$W/NETSURF/"
$DJ/${X}strip -o "$W/NETSURF/NETSURF.EXE" "$ns/nsfb"
if command -v upx > /dev/null; then
	upx -q --best "$W/NETSURF/NETSURF.EXE" > /dev/null || true
fi
cp "$here/README" "$W/NETSURF/README.TXT"
rm -f "$W/NETSURF.ZIP"
(cd "$W" && zip -qr NETSURF.ZIP NETSURF)
ls -l "$W/NETSURF.ZIP" "$W/NETSURF/NETSURF.EXE"
