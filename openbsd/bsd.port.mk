# At this point the port has defined its own targets, and the framework
# has yet to supply its defaults. Nix performs these phases itself.
.for hook in pre-extract do-extract post-extract pre-patch do-patch post-patch do-gen pre-fake
.if target(${hook})
NIXPORTS_UNSUPPORTED_HOOKS += ${hook}
.endif
.endfor

.include "bsd.port.base.mk"
