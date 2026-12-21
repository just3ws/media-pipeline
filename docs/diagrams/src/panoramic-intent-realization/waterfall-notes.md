# Waterfall chart notes

`waterfall.svg` is schematic and deliberately not to scale. It shows the observable intervals and fork/join shape, not measured production durations. Capture real event timestamps at named boundaries before plotting a calibrated waterfall. The terminal business interval ends at the maximum verification time among required dependencies. Optional dependencies may be reported separately but cannot silently change the success definition.
