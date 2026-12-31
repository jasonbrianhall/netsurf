# NetSurf for MS-DOS (DJGPP): build.sh copies this to Makefile.config.
# PREFIX is the build's DOS libraries (build.sh passes it).
NETSURF_FB_FRONTEND := sdl3
NETSURF_USE_ROSPRITE := NO
NETSURF_USE_RSVG := NO
NETSURF_USE_VIDEO := NO
NETSURF_USE_WEBP := NO
NETSURF_USE_JPEGXL := NO
# utf8proc's header; Watt-32's socket headers (none of its code: vmdos's
# socket layer is linked instead, through libcurl.pc)
CFLAGS += -I$(PREFIX)/include/libutf8proc -I$(PREFIX)/include/watt -DWATT32 -DWATT32_NO_OLDIES
# Resources: %NETSURFRES%, else C:\VMDOS\NETSURF. DJGPP's /dev/c/ names,
# as the list is split at colons.
NETSURF_FB_RESPATH := $${HOME}/.netsurf/:$${NETSURFRES}:/dev/c/VMDOS/NETSURF
NETSURF_FB_FONTPATH := /dev/c/VMDOS/NETSURF/FONTS
