# Kernel hardening shared by every host (from a lynis audit, 2026-11-19).
{ ... }:

{
  boot.kernel.sysctl = {
    # Kernel pointers hidden from everyone, root too (1 = from unprivileged users only).
    # perf then can't resolve kernel symbols.
    "kernel.kptr_restrict" = 2;
    # O_CREAT on someone else's FIFO or regular file in a sticky world-writable directory
    # (/tmp) fails, also in group-writable ones.
    "fs.protected_fifos" = 2;
    "fs.protected_regular" = 2;
    # No core dumps of setuid programs (their memory may hold secrets).
    "fs.suid_dumpable" = 0;
    # Unprivileged users can't make the kernel load TTY line-discipline modules (a
    # recurring source of kernel exploits).
    "dev.tty.ldisc_autoload" = 0;
  };

  # Rare network protocols, none used here, all with a history of kernel bugs: a socket()
  # call by any user would otherwise load their module.
  boot.blacklistedKernelModules = [ "dccp" "sctp" "rds" "tipc" ];
}
