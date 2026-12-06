// Base plate: dia150 x 8 disc with a printed roller race for the carousel.
// Race: annular channel, floor at p_race_floor_z (6), rim at the top face;
// rollers (dia6 x 5) stand on the floor and carry tier 1 exactly:
//   race_floor_z + roller_h == tier_z_0
// Center recess dia16 x 3 locates the post base (post base z = 5).
// Print flat, top face UP: the channel is a top-facing pocket, no supports.
include <params.scad>

difference() {
    cylinder(d = p_plate_d, h = p_plate_t, $fn = 160);
    // post locating recess
    translate([0, 0, p_plate_t - p_post_recess_depth])
        cylinder(d = p_post_recess_d, h = p_post_recess_depth + 0.5, $fn = 96);
    // race channel: annulus, floor at race_floor_z, open through the top face
    difference() {
        translate([0, 0, p_race_floor_z])
            cylinder(d = 2 * p_race_r_out, h = p_plate_t + 1, $fn = 160);
        translate([0, 0, p_race_floor_z - 0.5])
            cylinder(d = 2 * p_race_r_in, h = p_plate_t + 2, $fn = 128);
    }
}
