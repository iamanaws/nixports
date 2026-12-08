# Upstream

## par

The OpenBSD port [made multibyte support optional](https://github.com/openbsd/ports/commit/37bd63da358dc5645cfcccf345bbca107e9aaa1f).
The default build now uses a `char` buffer, but the [pledge error handler](https://github.com/openbsd/ports/commit/db1ad673f9f3eb16c9da5c16b9dac38c874f5d48)
still writes to it with `wcscpy`.

The [nixports recipe](../openbsd/pkgs/par/default.nix) uses `strcpy` for the
default build. The [regression test](../openbsd/pkgs/par/test.nix) checks the
error message. A ports fix must keep the wide-character handling in the
`i18n` flavor. [Stable Makefile](https://cvsweb.openbsd.org/checkout/ports/textproc/par/Makefile?rev=1.28)
and [ports patch](https://cvsweb.openbsd.org/checkout/ports/textproc/par/patches/patch-par_c?rev=1.2).
