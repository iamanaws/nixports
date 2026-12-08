# At this point the port has defined its own targets, and the framework
# has yet to supply its defaults. Nix performs these phases itself.
.for hook in pre-extract do-extract pre-patch do-patch pre-fake
.if target(${hook})
NIXPORTS_UNSUPPORTED_HOOKS += ${hook}
.endif
.endfor
.if target(post-extract)
NIXPORTS_POST_EXTRACT = Yes
.endif

.include "bsd.port.base.mk"
