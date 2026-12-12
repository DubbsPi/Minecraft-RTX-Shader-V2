#include "settings.glsl"

#if MAX_QUADS == 4194304
    const ivec3 workGroups = ivec3(16384, 1, 1);
#elif MAX_QUADS == 2359296
    const ivec3 workGroups = ivec3(9216, 1, 1);
#elif MAX_QUADS == 1048576
    const ivec3 workGroups = ivec3(4096, 1, 1);
#elif MAX_QUADS == 589824
    const ivec3 workGroups = ivec3(2304, 1, 1);
#elif MAX_QUADS == 262144
    const ivec3 workGroups = ivec3(1024, 1, 1);
#endif