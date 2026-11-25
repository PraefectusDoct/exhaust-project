# Engine mechanism view

Extend the existing programmatic UIFigure app. Keep the sidebar and existing
timeline layout; use a combined 2×2 grid: throttle/RPM graphs left, engine/intake views right, with the preview slider between the graphs.
Use base-MATLAB UIAxes graphics, persistent meshes, and transforms; no Simscape
license, audio reconstruction, or new background-computation infrastructure.

- A pure slider-crank function computes eight piston and rod positions in a
  simplified 90-degree V8 with four cross-plane throws and one throttle plate.
- A view class owns graphics and an optional silent-example timer. Native axes
  rotation/zoom and Reset view expose the cutaway without taking over the
  figure callbacks used to drag throttle points.
- Follow the generated audio timeline, including startup, on playback/seek.
  Integrate slowed display RPM once per timeline for stable phase when seeking;
  label visual slowdown and the display-speed cap explicitly.
- Provide a separate silent motion example with an example-only throttle slider.
  Stop its timer on close and return to the audio state when playback/seeking.
- Skip hidden-page geometry updates. Existing sound and physics stay unchanged.

Validate slider-crank rod lengths, bank geometry and throttle travel; inspect
the UI at closed/open throttle and different crank phases; verify playback,
seek, silent example, camera controls, and timer cleanup in MATLAB.
