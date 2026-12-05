# Device-specific profiles

This directory is reserved for small modules containing hardware-specific exceptions that cannot be supplied reliably by generic hardware detection.

Facter is feature-based: a PC does not need to be registered by model in this repository for CPU, GPU, controller, and other detected hardware to be configured.

Only retain verified model/vendor quirks here (for example, ASUS-specific WMI or firmware workarounds). Do not duplicate generic settings already provided by Facter, and do not put personal performance preferences here; those belong in `../tuning/`.

No live profile has been moved here yet. See [the hardware layout](../README.md) for the migration plan.