/*
 * iconv.h for NetSurf on MS-DOS (DJGPP has no iconv): iconv_open(),
 * iconv() and iconv_close() on libparserutils's own character sets
 * (UTF-8, UTF-16, ISO 8859, Windows code pages, US-ASCII ...), the ones
 * NetSurf reads pages in anyway. iconv-dos.c has the code.
 */
#ifndef NSDOS_ICONV_H
#define NSDOS_ICONV_H

#include <stddef.h>

typedef struct nsdos_iconv *iconv_t;

iconv_t iconv_open(const char *tocode, const char *fromcode);
size_t iconv(iconv_t cd, char **inbuf, size_t *inbytesleft,
	     char **outbuf, size_t *outbytesleft);
int iconv_close(iconv_t cd);

#endif
