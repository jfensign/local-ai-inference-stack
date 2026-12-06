// Universal collar - fits both The Ordinary dropper footprints (spec: Collar row).
// Print flat on bed, skirt down: skirt z=0..6, flange z=6..8.5.
// Values from params.py via params.scad:
//   p_collar_skirt_d  40.5  press-fit into dia 40 pocket (0.5 mm interference)
//   p_collar_skirt_h  6
//   p_collar_flang_d  41.5  60 ml body (dia 38.9) stands on the flange annulus
//   p_collar_flang_t  2.5
//   p_collar_throat_d 34    30 ml body (dia 33) centered, 1.0 mm diametral clearance
include <params.scad>

module collar() {
    difference() {
        union() {
            cylinder(h = p_collar_skirt_h, d = p_collar_skirt_d, $fn = 96);
            translate([0, 0, p_collar_skirt_h])
                cylinder(h = p_collar_flang_t, d = p_collar_flang_d, $fn = 96);
        }
        // through-bore: throat full height, open to the bed
        translate([0, 0, -0.5])
            cylinder(h = p_collar_skirt_h + p_collar_flang_t + 1,
                     d = p_collar_throat_d, $fn = 96);
    }
}

collar();
