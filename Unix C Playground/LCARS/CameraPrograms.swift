//
//  CameraPrograms.swift
//  Unix C Playground
//
//  C programs written for the LCARS camera-effects playground.
//

import Foundation

struct CameraProgram: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let code: String
}

enum CameraPrograms {
    static let all: [CameraProgram] = [
        CameraProgram(name: "ASCII Standard", code: """
        #include <stdio.h>
        #include <camera.h>

        /* LCARS CAMERA API
           cam_filter() picks a look (FILTER_*), cam_ascii() toggles the
           glyph composition, cam_density() sets glyph columns and
           cam_ramp() picks a character ramp:
           RAMP_STANDARD, RAMP_BLOCKS, RAMP_BINARY, RAMP_TACTICAL */

        int main()
        {
            cam_ascii(1);
            cam_density(110);
            cam_ramp(RAMP_STANDARD);
            cam_filter(FILTER_STANDARD);
            cam_intensity(96);
            cam_scanlines(40);

            printf("ASCII SENSOR ARRAY ONLINE.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Borg ASCII Grid", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            cam_ascii(1);
            cam_ramp(RAMP_BLOCKS);
            cam_filter(FILTER_BORG);
            cam_posterize(5);
            cam_glitch(72);
            cam_scanlines(38);
            cam_tint(80, 255, 110);
            cam_pulse(30);
            cam_particles(PARTICLE_DUST);

            printf("RESISTANCE IS FUTILE. PIXEL GRID ASSIMILATED.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Binary Datastream", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            int i;

            cam_ascii(1);
            cam_ramp(RAMP_BINARY);
            cam_density(132);
            cam_filter(FILTER_SUBSPACE);

            for (i = 0; i < 60; i++)
            {
                cam_glitch((i * 17) % 55);
                cam_scanlines(30 + (i * 7) % 45);
                cam_delay(70);
            }

            cam_glitch(12);
            printf("DATASTREAM CARRIER LOCKED.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Particle Storm", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            cam_ascii(1);
            cam_ramp(RAMP_TACTICAL);
            cam_filter(FILTER_WARP);
            cam_particles(PARTICLE_WARP);
            cam_warp(55);
            cam_glitch(20);

            printf("WARP FIELD: glyph streaks engaged.\\n");
            cam_delay(1600);
            cam_particles(PARTICLE_ION);
            printf("ION VORTEX: swirl mode engaged.\\n");
            cam_delay(1600);
            cam_particles(PARTICLE_OFF);
            printf("FIELD COLLAPSED.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Red Alert", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            cam_filter(FILTER_RED_ALERT);
            cam_intensity(92);
            cam_scanlines(55);
            cam_pulse(48);

            printf("RED ALERT: shields up, sensors locked.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Vulcan Scan", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            cam_filter(FILTER_VULCAN);
            cam_intensity(88);
            cam_scanlines(70);
            cam_glitch(8);
            cam_tint(120, 190, 255);

            printf("VULCAN SENSOR SWEEP: logic grid engaged.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Warp Ripple", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            int i;

            cam_filter(FILTER_WARP);
            printf("WARP FIELD: bending sensor geometry...\\n");

            for (i = 0; i < 90; i++)
            {
                cam_warp(25 + (i % 60));
                cam_glitch(10 + (i % 35));
                cam_delay(45);
            }

            cam_warp(55);
            cam_glitch(18);
            printf("WARP FIELD STABLE.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Borg Collective", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            cam_filter(FILTER_BORG);
            cam_posterize(5);
            cam_glitch(72);
            cam_scanlines(38);
            cam_tint(80, 255, 110);
            cam_pulse(30);

            printf("RESISTANCE IS FUTILE. PIXEL GRID ASSIMILATED.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Hologram", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            cam_filter(FILTER_HOLOGRAM);
            cam_intensity(86);
            cam_tint(120, 225, 255);
            cam_pulse(20);
            cam_zoom(112);

            printf("HOLO-EMITTER ONLINE.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Thermal Pulse", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            cam_filter(FILTER_THERMAL);
            cam_intensity(100);
            cam_posterize(12);
            cam_zoom(118);

            printf("THERMAL IMAGING: delta-v mapped to false colour.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "Subspace Glitch", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            int i;

            cam_filter(FILTER_SUBSPACE);

            for (i = 0; i < 80; i++)
            {
                cam_glitch(40 + (i * 17) % 60);
                cam_warp((i * 7) % 65);
                cam_delay(40);
            }

            cam_glitch(45);
            cam_warp(30);
            printf("SUBSPACE CARRIER REALIGNED.\\n");
            return 0;
        }
        """),

        CameraProgram(name: "LCARS Demo Reel", code: """
        #include <stdio.h>
        #include <camera.h>

        int main()
        {
            int f;

            for (f = FILTER_RED_ALERT; f <= FILTER_SUBSPACE; f++)
            {
                cam_filter(f);
                printf("LCARS PRESET %d ENGAGED\\n", f);
                cam_delay(900);
            }

            cam_filter(FILTER_STANDARD);
            printf("RETURNING TO STANDARD SENSOR FEED.\\n");
            return 0;
        }
        """),
    ]

    static let welcome = all[0].code
}
