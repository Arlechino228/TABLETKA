# ASUS hardware on Windows

For the current native transport, independently observed factory curves/temperature,
boost capability enumeration, interactive-only firmware validator and remaining blockers,
see [Native ASUS Phase 2](windows-hardware-phase2.md). The sections below preserve the
initial WMI-only validation record; Phase 2 supersedes its CPU-temperature and binary-transport limitations.

## Initial WMI-only implementation record

TABLETKA opens the local `root\wmi` namespace through native COM on a worker thread. It enumerates `AsusAtkWmi_WMNB` signatures, selects the active instance, and sends only the `DSTS` status query. Static device discovery runs on the first opening, on resume when the panel is open, and on demand. While the panel is open, fan readings refresh every three seconds. Closing the panel stops polling.

CPU and GPU fan RPM interpretation is enabled for `ASUS TUF Gaming A15 FA507NV_FA507NV` with BIOS `FA507NV.318`. The two fans were observed returning changing values with the presence bit set. The units are 100 RPM per count. Other models and BIOS versions can expose raw probe results in the diagnostic report. [ASUS device IDs in the Linux kernel](https://github.com/torvalds/linux/blob/master/include/linux/platform_data/x86/asus-wmi.h) · [Fan telemetry units](https://github.com/torvalds/linux/blob/master/drivers/platform/x86/asus-wmi.c) · [Microsoft WMI method signatures](https://learn.microsoft.com/windows/win32/api/wbemcli/nf-wbemcli-iwbemclassobject-getmethod)

## FA507NV with BIOS 318

| DSTS device | Result |
| --- | --- |
| CPU fan `0x00110013` | RPM available |
| GPU fan `0x00110014` | RPM available |
| Chassis fan `0x00110031` | Firmware reported unsupported |
| CPU / GPU curves `0x00110024` / `0x00110025` | WMI returned `0x80041001` |
| Firmware thermal profile `0x00120075` | WMI returned `0x80041001` |
| Fan boost `0x00110018` | Firmware reported unsupported |
| Thermal sensor `0x00110011` | Firmware reported unsupported |

The provider advertises `DSTS(Device_ID: uint32) → device_status: uint32` and `DEVS(Device_ID: uint32, Control_status: uint32) → result: uint32`. The signature establishes the WMI argument types. Model-specific profile IDs, write results, readback, curve buffer transport and factory restoration still require independent confirmation. Firmware profile switching, custom/automatic fan control, factory curves, fan duty, maximum cooling and ASUS power limits are currently unavailable. CPU temperature displays **N/A**. Builds with the Windows SDK WDDM headers query the discrete GPU temperature when Windows identifies exactly one hybrid discrete adapter on this model and reports a valid powered-on reading. The validation laptop's discrete GPU was asleep during the read-only check, so its temperature displayed **N/A**. TABLETKA leaves firmware cooling under its existing control. [Windows WDDM adapter performance data](https://learn.microsoft.com/windows-hardware/drivers/ddi/d3dkmthk/ns-d3dkmthk-_d3dkmt_adapter_perfdata)

## Windows power settings and presets

The Windows power controls use PowrProf. They read the active plan and expose its available processor boost and minimum/maximum performance settings separately for AC and battery. Windows 11 user-configured power modes appear when the documented APIs are available and report a recognized mode. The verified Windows 10 22H2 host has the processor plan settings. The Battery & Power panel retains its existing Windows power-plan selector. [Windows power mode API](https://learn.microsoft.com/en-us/windows/win32/api/powrprof/nf-powrprof-powergetuserconfiguredacpowermode) · [Write a Windows plan value](https://learn.microsoft.com/en-us/windows/win32/api/powersetting/nf-powersetting-powerwriteacvalueindex)

Quiet uses efficiency mode and disables CPU boost. Balanced uses balanced mode and enables boost. Gaming requests best performance and enables boost. Maximum Performance requests best performance and aggressive boost. Built-in presets apply the fields supported by the selected power source. Systems with boost settings alone use the boost portions of those presets. Custom presets capture the selected source's available settings and can be renamed, duplicated or deleted.

The worker serializes writes, compares the current plan and settings with the displayed values, and verifies the result. If a multi-setting operation fails, TABLETKA attempts to restore values it changed. Preset assignments for plugging in and switching to battery default to Off. Applying an assigned preset at startup requires the separate startup checkbox. These presets change Windows settings only.

## Read-only laptop validation

1. Close any running TABLETKA instance and start your rebuilt executable with `--hardware-read-only`.
2. Open **Hardware & Performance** from the island or the Battery & Power panel. Check both fan readings. A real zero is shown as **0 RPM**.
3. Open **Diagnostics**, select **Refresh**, and copy the report. Check the model, BIOS, signatures, status words, HRESULTs, and any competing processes. On other hardware, keep raw results separate from confirmed RPM.
4. Close and reopen the panel, then repeat after sleep and resume. If WMI reports a permission error, include the HRESULT in the report along with whether TABLETKA ran under a normal local account.
5. For separate write testing after authorization, start normally with read-only mode off. Record the current AC and battery plan settings, modify one Windows setting, verify it in TABLETKA and Windows, then restore it. Test preset switching and startup opt-in independently. No firmware write path is enabled.

Before enabling a firmware control for any model and BIOS, obtain a documented or independently verified interface for it. Verify the argument layout, units and feature discovery, determine how to read back the active value, and confirm a factory restoration path. Validate any fan curve's point count, temperature and duty limits, profile scope and restoration before enabling writes.
