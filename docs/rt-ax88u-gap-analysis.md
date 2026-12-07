# RT-AX88U port — status

The status tables that used to live here were hand-maintained and drifted
6 of 8 "critical" claims out of date (initramfs, systemd override, root
filesystem, bootloader). They are now executable:

    scripts/verify-port.sh              # code facts + stale-claim lint
    nix build .#checks.x86_64-linux.port-facts

Do not reintroduce a prose status table. If a fact matters, add an assertion
to that script.

## Open questions the checks cannot answer

1. **Secure boot.** Stock and Merlin firmware ship `vmlinux.sig` next to
   `vmlinux.lz`; whether the RT-AX88U CFE enforces the signature on a
   user-supplied UBI image is untested. If it does, a custom kernel needs a
   CFE bypass, not a build fix.
2. **Stub semantics.** The Merlin `httpd` links against stub implementations
   of the hardware-dependent entry points. Which pages silently no-op (most
   importantly `notify_rc`, i.e. "apply settings") is only knowable by
   running the UI, not by reading the tree.

Everything else about the port is derivable from the code, the kernel
package, and `docs/rt-ax88u-stock-firmware-analysis.md`.
