.include "${.CURDIR}/Makefile"

# Nix owns the build directory, dependencies and installation prefix.
# Use the port's own hooks and the upstream defaults for each phase.
.if !empty(CONFIGURE_STYLE) || !empty(MODULES:Ncompiler) || !empty(PATCHFILES) || ${SEPARATE_BUILD:L} != "no"
.BEGIN:
	@echo "nixports: unsupported build settings for '${PKGPATH}': CONFIGURE_STYLE='${CONFIGURE_STYLE}' MODULES='${MODULES}' PATCHFILES='${PATCHFILES}' SEPARATE_BUILD='${SEPARATE_BUILD}'" >&2
	@false
.endif
.if !empty(NIXPORTS_UNSUPPORTED_HOOKS)
.BEGIN:
	@echo "nixports: unsupported hooks in '${PKGPATH}': ${NIXPORTS_UNSUPPORTED_HOOKS}" >&2
	@false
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
