# Anbernic RG353M defaults for hako-session (overridden by
# /etc/default/hako-session and /etc/hako/session.d/*.sh).

# The panel is landscape (640x480, newvision nv3051d): no rotation.
HAKO_ROTATE=0

# Built-in pad: rg353m-padmerge offers the three source devices as one
# "Anbernic RG353M Gamepad" (bus 0x19, 484b:3531). The face buttons are
# printed in the Nintendo layout (A right, B bottom, X top, Y left).
SDL_GAMECONTROLLERTYPE=0x484b/0x3531=SwitchPro

# Mapping by position. Buttons in evdev code order:
#   b0 SOUTH  b1 EAST  b2 NORTH  b3 WEST  b4 TL  b5 TR  b6 TL2  b7 TR2
#   b8 SELECT  b9 START  b10 MODE (F)  b11 THUMBL  b12 THUMBR
# axes a0 ABS_X  a1 ABS_Y  a2 ABS_RX  a3 ABS_RY, d-pad = hat 0.
# The GUID has no name CRC (bytes 2-3 = 0), which SDL accepts for any name.
SDL_GAMECONTROLLERCONFIG="190000004b4800003135000001000000,Anbernic RG353M Gamepad,a:b0,b:b1,x:b3,y:b2,leftshoulder:b4,rightshoulder:b5,lefttrigger:b6,righttrigger:b7,back:b8,start:b9,guide:b10,leftstick:b11,rightstick:b12,dpup:h0.1,dpdown:h0.4,dpleft:h0.8,dpright:h0.2,leftx:a0,lefty:a1,rightx:a2,righty:a3,platform:Linux,"

# GPU: Mali-G52 (Bifrost) with panfrost from Debian's Mesa (25.0). panfrost
# offers desktop OpenGL only up to 3.1 on this GPU (3.2 needs geometry shaders),
# and raylib asks for a 3.3 core context: "Failed to initialize graphics device".
# Report 3.3 / GLSL 3.30; raylib (and SDL / Siv3D on GLES) work with it
# (checked on the device: "3.3 (Core Profile) Mesa 25.0.7").
MESA_GL_VERSION_OVERRIDE=3.3
MESA_GLSL_VERSION_OVERRIDE=330
