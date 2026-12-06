// Loose race roller: dia6 x 5 cylinder, flat top/bottom.
// Print standing (bed face = bottom flat), a batch at a time.
include <params.scad>

cylinder(d = p_roller_d, h = p_roller_h, $fn = 64);
