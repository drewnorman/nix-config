# OBS virtual camera and microphone

The virtual camera carries video only. OBS sends monitored audio to **OBS Bus** (`obs_bus`). **OBS Mic** (`obs_mic`) exposes the stereo monitor `obs_bus.monitor` as a microphone for other applications. Keep the desktop output on speakers or headphones.

## Set up OBS

1. Add a webcam as a Video Capture Device and clips as Media Sources. For your microphone, add an Audio Input Capture source using its PulseAudio/PipeWire device. Avoid opening the webcam's ALSA device directly.
2. In **Settings → Audio → Advanced**, set **Monitoring Device** to **OBS Bus**. In **Advanced Audio Properties**, choose **Monitor and Output** for the microphone and any clips you want to send.
3. Click **Start Virtual Camera**. In the receiving application, select **OBS Virtual Camera** and **OBS Mic**. Keep incoming audio out of the OBS mix to avoid feedback.

In Google Meet on Chromium, select **OBS Mic** as the microphone and headphones as the meeting output. Meet uses the same OBS bus as other applications. If clips sound muffled, check Meet’s noise cancellation setting. See [desktop audio controls](desktop.md#ags-controls-and-audio) for device selection and AirPods shortcuts.

## Troubleshooting and persistence

Use `pavucontrol` to inspect the audio devices. If a saved selection no longer resolves, reselect **OBS Bus** in the OBS profile and **OBS Mic** in the receiving application.

If **Start Virtual Camera** is missing after a system update, compare `uname -r` with `ls /run/current-system/kernel-modules/lib/modules`. The virtual camera module must match the running kernel. If they differ, reboot into the updated system when convenient.

OBS saves scenes and profiles automatically in `~/.config/obs-studio`. This directory is persisted across reboots. Use **Scene Collection → Export** to save a scene collection as JSON in `~/documents` or another persisted directory. Back up referenced media and profiles separately.
