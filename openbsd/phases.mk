.include "${.CURDIR}/Makefile"

# Nix owns the build directory, dependencies and installation prefix.
# Use the port's own hooks and the upstream defaults for each phase.
_NIXPORTS_MODULES = ${MODULES:Ncompiler:Ngnu:Ndist-tuple}
.for module in ${NIXPORTS_MODULES}
_NIXPORTS_MODULES := ${_NIXPORTS_MODULES:N${module}}
.endfor
.if !empty(CONFIGURE_STYLE:Ngnu:Ncmake) || !empty(_NIXPORTS_MODULES) || !empty(PATCHFILES)
.BEGIN:
	@echo "nixports: unsupported build settings for '${PKGPATH}': CONFIGURE_STYLE='${CONFIGURE_STYLE}' MODULES='${MODULES}' PATCHFILES='${PATCHFILES}' SEPARATE_BUILD='${SEPARATE_BUILD}'" >&2
	@false
.endif
.if !empty(NIXPORTS_UNSUPPORTED_HOOKS)
.BEGIN:
	@echo "nixports: unsupported hooks in '${PKGPATH}': ${NIXPORTS_UNSUPPORTED_HOOKS}" >&2
	@false
.endif

CONFIGURE_ARGS += ${NIXPORTS_CONFIGURE_ARGS}
.if ${CONFIGURE_STYLE:Mgnu}
# Probe the Nix build environment. The stock site cache records paths in /usr.
_CONFIG_SITE = /dev/null
.endif
.if ${CONFIGURE_STYLE:Mcmake}
MAKE_ENV += MAKEFLAGS=
CONFIGURE_ENV += MAKEFLAGS=
# CMake finds the toolchain on PATH. The ports module pins base-system tools.
CONFIGURE_ARGS := ${CONFIGURE_ARGS:N-DCMAKE_*=/usr/bin/*} -DCMAKE_INSTALL_PREFIX=${PREFIX}
.endif

nixports-prepare:
	mkdir -p ${WRKBUILD}

nixports-configure: nixports-prepare
nixports-post-extract:
.if defined(NIXPORTS_POST_EXTRACT)
nixports-post-extract: post-extract
.endif
nixports-post-patch:
.if target(post-patch)
nixports-post-patch: post-patch
.endif

.if target(do-gen)
nixports-prepare: do-gen
.endif

.if !target(do-build)
do-build:
	cd ${WRKBUILD} && ${SETENV} ${MAKE_ENV} ${MAKE_PROGRAM} ${MAKE_FLAGS} -f ${MAKE_FILE} ${ALL_TARGET}
.endif
.if !target(do-test)
do-test:
	cd ${WRKBUILD} && ${SETENV} ${ALL_TEST_ENV} ${MAKE_PROGRAM} ${ALL_TEST_FLAGS} -f ${MAKE_FILE} ${TEST_TARGET}
.endif
.if !target(do-install)
do-install:
	cd ${WRKBUILD} && ${SETENV} ${MAKE_ENV} ${MAKE_PROGRAM} ${ALL_FAKE_FLAGS} PREFIX=${PREFIX} -f ${MAKE_FILE} ${FAKE_TARGET}
.endif

.for phase in configure build test install
nixports-${phase}:
.if ("${phase}" != "test" || ${NO_TEST:L} != "yes") && ("${phase}" != "build" || ${NO_BUILD:L} != "yes")
.for hook in pre do post
.if target(${hook}-${phase})
nixports-${phase}: ${hook}-${phase}
.endif
.endfor
.endif
.endfor
