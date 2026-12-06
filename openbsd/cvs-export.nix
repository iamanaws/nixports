{
  cvs,
  lib,
  openssh,
  writeShellScript,
  writeShellScriptBin,
}:
let
  ssh = writeShellScript "anoncvs-ssh" ''
    exec ${lib.getExe' openssh "ssh"} -F /dev/null -o BatchMode=yes -o StrictHostKeyChecking=yes \
      -o UserKnownHostsFile=${./known_hosts} "$@"
  '';
in
writeShellScriptBin "export-ports" ''
  export CVS_RSH=${ssh}
  date=$2
  date=''${date/T/ }
  exec ${lib.getExe' cvs "cvs"} -f -Q -z4 -d anoncvs@anoncvs.fr.openbsd.org:/cvs \
    export -r "$1" -D "''${date%Z} UTC" ports
''
