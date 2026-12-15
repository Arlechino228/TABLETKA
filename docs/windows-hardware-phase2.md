> Historical build notes. For native Windows packages use [the current instructions](../README.md#build-and-run-with-msvc).

# Native ASUS Phase 2 — implementation and validation record

Work performed in `D:\projects\ctrl\TABLETKA` on `develop-windows`, 10 December 2026.
No commit, push, branch change, release workflow, driver installation or physical firmware
write was performed. The installed TABLETKA version was not replaced.

## What is implemented

* `AsusTransport` separates typed, fixed ASUS operations from policy and QML. Native
  ATKACPI transport supports bounded variable-size requests/responses, scalar results,
  structured Win32 errors, RAII handles and reconnect after driver errors. No arbitrary
  IOCTL/device/address interface is exposed to QML. Read-only WMI COM remains available
  through the same abstraction; its scalar signature is never used to fake binary data.
* `AsusFirmware` implements firmware profile and independent CPU/GPU curve command
  serialization, per-profile factory retrieval, strict parsing, curve validation and an
  explicitly interactive validation transaction. The order is base firmware policy, CPU
  curve, GPU curve, separately confirmed recovery preset. A failure skips dependent writes.
* The application reuses its existing hardware worker and existing graph. It displays native
  firmware capabilities and read-only factory previews for Balanced/Silent/Turbo. It does
  not enable unverified application writes or silently repair malformed factory curves.
* Existing WMI fan readings are retained. Native fan reads are fallback only; CPU firmware
  temperature is now read through ATKACPI. Windows `CurrentMhz` is reported separately as
  a throttle-derived clock, **not an effective measured clock or CPU package power**.
* Windows CPU boost AC/DC choices are enumerated with `PowerReadPossibleValue`, restricted
  to the returned values 0–6, and revalidated before native PowrProf writes. Existing
  expected-plan checks, permission checks, readback and rollback remain in place. The
  previous QML list used every label without capability enumeration; it now sends the
  actual enumerated value, even if the option list is sparse.
* Sleep clears the newly added volatile readings/capabilities and forces rediscovery.
* `tabletka_hardware_probe` is part of the full Windows CMake build, rather than only an
  ignored diagnostic build directory. Default operation is read-only. Interactive mode
  requires a real terminal, a report/backup path, exact model/BIOS, no detected competing
  managers, explicit profile/recovery choices and a separate `WRITE` confirmation for
  **every** command, including recovery. It accepts no power-limit, GPU, EC or register
  write requests. Two probe validation sessions are excluded with a session mutex.
* Probe reports contain transport, raw returned bytes, firmware acknowledgement, operator
  observations, sensor snapshots and recovery result. Acknowledgement does not set a
  `hardwareVerified` flag or unlock application controls. Reports require human review.

## Independently observed on the laptop

Read-only report:
`build/windows-x64/hardware-phase2-20261210-173214.json`.

| Item | Observed |
| --- | --- |
| Manufacturer/model | ASUSTeK COMPUTER INC. / ASUS TUF Gaming A15 FA507NV_FA507NV |
| BIOS | FA507NV.318 |
| OEM driver | ASUS System Control Interface v3, 3.1.64.0, signed, ASUSTeK, oem14.inf |
| CPU firmware temperature | 51°C |
| Windows mean throttle clock | 3201 MHz |
| CPU/GPU fans | 2800/2800 RPM in the final capture |
| Windows boost | All seven values 0,1,2,3,4,5,6 enumerated; AC/DC initially 0 |
| Native thermal policy query | Completed, raw first word 0x00010003 |
| WMI thermal policy/curve queries | WMI 0x80041001 |
| Native curve queries | Completed, 64-byte returned buffers with 16-byte leading data and zero suffix |
| Competing processes | GHelper.exe and AsusOptimization.exe (left running) |

The same endpoints succeed via the native device while the WMI scalar provider fails. This
is evidence of a provider/transport limitation, **not proof that the firmware feature is
unsupported**. The thermal status is not interpreted as the active profile; active-mode
readback remains unknown. Legacy fan boost was separately queried and was unavailable;
it is not assumed to be the same feature as thermal policy.

Factory curve status in this capture:

| Profile | CPU | GPU |
| --- | --- | --- |
| Balanced | Eight valid points | Duty decreases; preview/write test refused |
| Silent | Valid, repeated terminal temperature | Valid, repeated terminal temperature |
| Turbo | Eight valid points | Eight valid points |

Repeated tail temperatures are permitted by the referenced Linux validation contract
(nondecreasing temperatures and duty), so they are retained exactly, not modified. A
decreasing duty is rejected. Accepting a factory read is not proof of safe write behavior.
Initial custom tests retain exact factory temperature bins and prohibit decreasing cooling
below the factory duty at any point. The graph's existing 0–255 representation is converted
to the native percentage bytes with explicit rounding; raw firmware bytes remain in reports.

## What remains blocked, and why

**This is not a completed G-Helper-equivalent feature set.** Physical firmware profile,
custom-curve and automatic-default restoration behavior has not been tested or verified.
The new implementation permits a separately authorized validation session; normal UI writes
remain disabled. An explicit recovery preset is not advertised as restoring an unreadable
previous mode or previous custom curve. Runtime firmware-profile persistence/startup replay
and firmware fields in automatic/custom presets must wait for this validation. Existing
Windows-only preset creation/rename/duplicate/delete/assign/startup opt-in is preserved.

SPL/SPPT/FPPT endpoints return a presence/status value of `0x00010000`. This does **not**
establish that a current limit is zero watts, its units, or min/max/default values. The
upstream ASUS firmware-attribute driver uses per-model, separate AC/DC tables; the inspected
table has no FA507NV match. Values for neighboring Intel FX507 or other AMD models cannot
be substituted. The native request allowlist rejects power-limit writes at serialization
time, including in interactive validation. No fake percentage slider is labeled watts.

GPU Dynamic Boost/thermal endpoints likewise respond without verified local constraints.
NVML tuning, thermal targets, offsets, custom GPU limits, Ultimate/automatic GPU switching,
battery/display/keyboard additions and integrated firmware profiles are not implemented in
this phase. Existing WDDM GPU-temperature handling is retained. The new engine never
initializes NVIDIA or wakes the GPU to fetch additional telemetry. CPU package power and
unimplemented GPU measurements remain unavailable rather than being inferred from limits.

The current G-Helper/ASUS optimization processes preclude an isolated write-validation
session. The probe refuses rather than stopping them. This is diagnostic detection only;
it cannot discover every service, scheduled task or kernel client. Operator confirmation
of other controllers remains required.

## Build, launcher and tests

The baseline already had a working MSVC/Craft launcher. It was preserved and extended with
`-Configure`, `-Probe` and `-ValidateHardware`. `-Configure` forces a real CMake configuration
through the selected Craft prefix. KF6CalendarCore resolved successfully at
`build/craft/lib/cmake/KF6CalendarCore`; no dependency was removed or fabricated. MSVC 18.6
Build Tools and the repository's existing Qt/KDE Craft packages are used. MinGW is not used.

The full `dynamic-island.exe`, hardware probe and tests built successfully. A subsequent
CPU-clock addition exposed the Windows SDK's documented missing processor-power structure;
the code now defines the documented 24-byte ABI under a local type name. The final build
and all **19/19 CTest suites passed**. The new mock suite tests request bytes, allowed
operations, binary response sizes/padding, firmware acknowledgements, curve bounds/floors,
unsupported devices, preflight-before-write, application order, partial failure and recovery
refusal. QML tests cover sparse boost values and non-writable factory previews. Existing
Windows worker/preset/error tests still pass. The first-frame application smoke test passed.
The headless QML runner retains a pre-existing Craft font-directory warning; no full visual
QA or per-monitor DPI validation was performed for this phase.

All Linux backend files and Linux CMake branches remain unchanged. A Linux runtime/build
test cannot be claimed from this Windows environment. Shared `FanCurveGraph.qml` and
`HardwarePanel.qml` were not modified. No broad firmware scan or exploratory write occurred.

Commands from PowerShell:

```powershell
Set-Location 'D:\projects\ctrl\TABLETKA'
.\run-dev.ps1                           # Incremental build + development GUI, hardware read-only
.\run-dev.ps1 -Configure -BuildOnly -Test # Force Craft configure, full build and tests
.\run-dev.ps1 -SmokeTest                 # Read-only first-frame check, then exits
.\run-dev.ps1 -Probe                     # Read-only JSON report, no firmware writes
```

The development GUI keeps its separate `--development` instance/configuration and always
uses `--hardware-read-only` through this launcher. Existing installed release files are not
overwritten. The launcher scopes environment changes to its process and restores them.

## Next manually authorized hardware-validation session

1. Save work, use a stable power source, close the TABLETKA GUI and manually close other
   controllers. Do not uninstall or disable ASUS software. `-Probe` should report no
   competing processes; if AsusOptimization remains active, investigate ownership and
   overlap before proceeding. No validation is appropriate while competing writers remain.
2. Record current OEM preset, temperatures/fans and AC/DC state independently. Have a known
   OEM preset recovery method available. Do not assume scalar DSTS reports the current mode.
3. Only after separately authorizing the write test, run in a real interactive PowerShell:

   ```powershell
   .\run-dev.ps1 -ValidateHardware
   ```

   Choose a single base-preset test first, with `none` for curves. Select a known Balanced
   or Silent recovery preset. Read every request; type `WRITE` only for the command you
   authorize. Record physical/OEM behavior after each acknowledgement. Recovery is another
   separately confirmed write. Cancellation can leave the test preset selected; the report
   says recovery is unacknowledged, and the user must use their OEM recovery controls.
4. Repeat for individual modes only after reviewing the first report. Test Turbo only on
   AC. Do not stress the laptop or issue broad/automatic sweeps.
5. After independently establishing base-preset recovery, test one fan at a time against a
   valid factory baseline. Provide 32 hex characters only: eight temperature bytes then
   eight duty percentages. The probe rejects malformed/decreasing/below-factory edits
   before any mode write. It never writes while graph points move.
6. Confirm the selected base preset restores automatic cooling and record fan/temperature
   behavior. An acknowledgement alone does not establish restoration. If it fails, do not
   enable app writes or startup replay; retain automatic firmware control via OEM controls.
7. For SPL/SPPT/FPPT, obtain an ASUS FA507NV.318-specific AC/DC specification or an approved
   firmware-analysis/measurement workflow establishing device mapping, units, min/max,
   default/reset semantics and accepted behavior. Compare against Linux attribute definitions
   only as references. No power write test is offered until those constraints exist.

## Sources / licensing

The transport and business logic were independently written in C++. No G-Helper source,
library, executable, IPC or runtime dependency was used. Linux is a protocol reference,
not an imported implementation; its GPL source has not been copied into this repository.
The installed proprietary signed ASUS driver is not redistributed. Qt/KDE and the existing
repository licenses continue to apply. No unsigned driver or Windows security bypass exists.

* [Linux ASUS ACPI identifiers](https://github.com/torvalds/linux/blob/master/include/linux/platform_data/x86/asus-wmi.h)
* [Linux curve retrieval, format, validation, thermal-policy/default handling](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/asus-wmi.c)
* [ASUS firmware attributes](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/asus-armoury.c)
* [Model-specific power constraint tables](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/asus-armoury.h)
* [Windows possible boost values](https://learn.microsoft.com/en-us/windows/win32/api/powrprof/nf-powrprof-powerreadpossiblevalue)
* [Windows processor clock ABI and limitations](https://learn.microsoft.com/en-us/windows/win32/power/processor-power-information-str)

## Exact source/document paths changed

* `D:\projects\ctrl\TABLETKA\CMakeLists.txt`
* `D:\projects\ctrl\TABLETKA\run-dev.ps1` (pre-existing untracked file, extended)
* `D:\projects\ctrl\TABLETKA\src\windows\asushardware.cpp`
* `D:\projects\ctrl\TABLETKA\src\windows\asustransport.h`
* `D:\projects\ctrl\TABLETKA\src\windows\asustransport.cpp`
* `D:\projects\ctrl\TABLETKA\src\windows\asusfirmware.h`
* `D:\projects\ctrl\TABLETKA\src\windows\asusfirmware.cpp`
* `D:\projects\ctrl\TABLETKA\src\windows\windowshardwarecontrol.cpp`
* `D:\projects\ctrl\TABLETKA\qml\WindowsHardwarePanel.qml`
* `D:\projects\ctrl\TABLETKA\tools\tabletka_hardware_probe.cpp`
* `D:\projects\ctrl\TABLETKA\tests\cpp\tst_asustransport.cpp`
* `D:\projects\ctrl\TABLETKA\tests\tst_windowshardwarepanel.qml`
* `D:\projects\ctrl\TABLETKA\docs\windows-hardware.md`
* `D:\projects\ctrl\TABLETKA\docs\windows-hardware-phase2.md`

Original existing source files were backed up under `build/phase2-source-backup` before
replacement. Diagnostic/build artifacts stay under `build`; no installed files were changed.
