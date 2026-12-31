/*
 * netsurf-dos.c: what NetSurf needs on MS-DOS beyond curl, OpenSSL and
 * ssh's socket layer (../openssh/dos-sock.c, ../openssl/ossl-dos.c):
 *
 *  - dos_sock_fail: without the TCP/IP settings (no STARTNET yet) the
 *    socket layer would print "ssh: ..." and end the program; for NetSurf
 *    it keeps the message and the fetch fails (local files still work)
 *  - NETSURF_LOG=file: stderr (NetSurf's log with -v) into that file
 *  - iconv, which DJGPP doesn't have (below)
 *
 * iconv on libparserutils's codecs:
 *
 * Each character goes from the source character set to UCS-4 (the
 * codecs' common form) and on to the target one. Characters the target
 * can't hold become its replacement character (//TRANSLIT and //IGNORE
 * are taken as that). Errors are iconv's: E2BIG when the output is full
 * (that character is left unread), EINVAL for a sequence cut off at the
 * end of the input, EILSEQ for one that can't be decoded.
 */
#include <errno.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <parserutils/charset/codec.h>
#include "iconv.h"

/* --- the socket layer's failures --- */

extern void (*dos_sock_fail)(const char *msg);	/* dos-sock.c */

/* the last one, for a page that says why ("run STARTNET") */
char netsurf_dos_net_error[200];

static void net_error(const char *msg)
{
	strncpy(netsurf_dos_net_error, msg, sizeof netsurf_dos_net_error - 1);
}

static void __attribute__((constructor)) netsurf_dos_init(void)
{
	const char *log = getenv("NETSURF_LOG");

	dos_sock_fail = net_error;

	/* NETSURF_LOG=file: NetSurf's log (NSFB -v) there; the screen
	 * is in graphics mode and DOS can't send stderr to a file */
	if (log != NULL && *log != 0)
		freopen(log, "w", stderr);
}

struct nsdos_iconv {
	parserutils_charset_codec *from;
	parserutils_charset_codec *to;
};

/* "UTF-8//TRANSLIT" -> "UTF-8" (in buf) */
static const char *base_name(const char *name, char *buf, size_t len)
{
	const char *slash = strchr(name, '/');
	size_t n = slash ? (size_t)(slash - name) : strlen(name);

	if (n >= len)
		n = len - 1;
	memcpy(buf, name, n);
	buf[n] = 0;
	return buf;
}

static parserutils_charset_codec *codec(const char *name)
{
	parserutils_charset_codec *c = NULL;
	parserutils_charset_codec_optparams p;
	char buf[64];

	if (parserutils_charset_codec_create(base_name(name, buf, sizeof buf),
					     &c) != PARSERUTILS_OK)
		return NULL;

	p.error_mode.mode = PARSERUTILS_CHARSET_CODEC_ERROR_LOOSE;
	parserutils_charset_codec_setopt(c, PARSERUTILS_CHARSET_CODEC_ERROR_MODE, &p);
	return c;
}

iconv_t iconv_open(const char *tocode, const char *fromcode)
{
	struct nsdos_iconv *cd = calloc(1, sizeof(*cd));

	if (cd == NULL) {
		errno = ENOMEM;
		return (iconv_t)-1;
	}
	cd->from = codec(fromcode);
	cd->to = codec(tocode);
	if (cd->from == NULL || cd->to == NULL) {
		iconv_close(cd);
		errno = EINVAL;
		return (iconv_t)-1;
	}
	return cd;
}

int iconv_close(iconv_t cd)
{
	if (cd == NULL || cd == (iconv_t)-1)
		return 0;
	if (cd->from != NULL)
		parserutils_charset_codec_destroy(cd->from);
	if (cd->to != NULL)
		parserutils_charset_codec_destroy(cd->to);
	free(cd);
	return 0;
}

size_t iconv(iconv_t cd, char **inbuf, size_t *inbytesleft,
	     char **outbuf, size_t *outbytesleft)
{
	const size_t done = 0; /* iconv: irreversible conversions */

	if (cd == NULL || cd == (iconv_t)-1) {
		errno = EBADF;
		return (size_t)-1;
	}

	/* no input: back to the initial state */
	if (inbuf == NULL || *inbuf == NULL) {
		parserutils_charset_codec_reset(cd->from);
		parserutils_charset_codec_reset(cd->to);
		return 0;
	}

	while (*inbytesleft > 0) {
		uint8_t ucs4[4], tmp[16];
		const uint8_t *usrc;
		size_t used = 0, uleft, outlen;
		uint8_t *t = tmp;
		size_t tlen = sizeof tmp;
		parserutils_error err;

		/* One character in. The codecs read on past a full output
		 * buffer (they keep what they read), so give them one byte
		 * at a time until a character comes out. */
		for (;;) {
			const uint8_t *src = (const uint8_t *)*inbuf + used;
			size_t srclen = 1;
			uint8_t *u = ucs4;
			size_t ulen = sizeof ucs4;

			err = parserutils_charset_codec_decode(cd->from, &src,
					&srclen, &u, &ulen);
			used += 1 - srclen;
			if (ulen != sizeof ucs4)
				break; /* a character */
			if (err == PARSERUTILS_NEEDDATA ||
			    (err == PARSERUTILS_OK && srclen == 0)) {
				if (err == PARSERUTILS_OK) {
					/* taken with nothing out (a BOM) */
					*inbuf += used;
					*inbytesleft -= used;
					used = 0;
					if (*inbytesleft == 0)
						return done;
					continue;
				}
				if (used < *inbytesleft)
					continue;
				parserutils_charset_codec_reset(cd->from);
				errno = EINVAL;
				return (size_t)-1;
			}
			parserutils_charset_codec_reset(cd->from);
			errno = EILSEQ;
			return (size_t)-1;
		}

		/* and out, if it fits */
		usrc = ucs4;
		uleft = sizeof ucs4;
		err = parserutils_charset_codec_encode(cd->to, &usrc, &uleft,
						       &t, &tlen);
		if (err != PARSERUTILS_OK && uleft != 0) {
			parserutils_charset_codec_reset(cd->from);
			errno = EILSEQ;
			return (size_t)-1;
		}
		outlen = sizeof tmp - tlen;
		if (outlen > *outbytesleft) {
			/* left unread: the codec forgets the bytes */
			parserutils_charset_codec_reset(cd->from);
			errno = E2BIG;
			return (size_t)-1;
		}

		memcpy(*outbuf, tmp, outlen);
		*outbuf += outlen;
		*outbytesleft -= outlen;
		*inbuf += used;
		*inbytesleft -= used;
	}

	return 0;
}
