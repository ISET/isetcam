# Optics Samples Overview

This directory contains optics-focused samples for ISETCam.

## Layout

- Root scripts (`samples/optics`): core diffraction, shift-invariant, PSF/OTF, and microlens samples.
- `flare/`: flare and aperture-structure experiments.
- `focus_dof/`: depth-of-field and defocus analyses.
- `raytrace/`: synthetic and ray-trace PSF workflows.
- `wavefront/`: wavefront modeling, plotting, and Zernike workflows.
- `chromAb/`: legacy chromatic-aberration material (archival/external-tool dependent).

## How To Run

Run one sample:

```matlab
ieSampleTest('selection','s_opticsFlare')
```

Run from a starting point:

```matlab
ieSampleTest('start','s_opticsFlare')
```

Run all samples:

```matlab
ieSampleTest
```

## Notes

- Prefer scripts in the active subdirectories listed above.
- Treat `chromAb` as archival unless you specifically need those historical/external-tool workflows.
