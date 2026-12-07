{
  cvs,
  lib,
  stdenv,
  openssh,
  writeShellScript,
  writeShellScriptBin,
}:
let
  # The Debian patch set also defines xalloc_die in getdate.c.
  client =
    if stdenv.hostPlatform.isOpenBSD then
      cvs.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace lib/Makefile.am \
            --replace-fail 'libcvs_a_SOURCES += xalloc-die.c' ""
        '';
      })
    else
      cvs;
  ssh = writeShellScript "anoncvs-ssh" ''
    exec ${lib.getExe' openssh "ssh"} -F /dev/null -o BatchMode=yes -o StrictHostKeyChecking=yes \
      -o UserKnownHostsFile=${./known_hosts} "$@"
  '';
in
writeShellScriptBin "export-ports" ''
  export CVS_RSH=${ssh}
  date=$2
  date=''${date/T/ }
  exec ${lib.getExe' client "cvs"} -f -Q -z4 -d anoncvs@anoncvs.fr.openbsd.org:/cvs \
    export -r "$1" -D "''${date%Z} UTC" ports
''
