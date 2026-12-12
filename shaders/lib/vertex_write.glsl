bool wantWrite = valid && TriCounter.captureFlag != 0u;
bool doWrite = false;
uint vertexIndex = 0u;


#ifdef USE_SUBGROUPS
    uvec4 ballotValid = subgroupBallot(valid);
    uvec4 ballotWrite = subgroupBallot(wantWrite);
    uint totalValid = subgroupBallotBitCount(ballotValid);
    uint totalWrite = subgroupBallotBitCount(ballotWrite);
    uint rankWrite = subgroupBallotExclusiveBitCount(ballotWrite);

    // Round to 4 so a quad never straddles two allocations
    uint allocWrite = (totalWrite + 3u) & ~3u;
    uint baseWrite = 0u;
    if (subgroupElect()) {
        if (totalValid > 0u) atomicAdd(TriCounter.frameVertexCount, totalValid);
        if (allocWrite > 0u) baseWrite = atomicAdd(TriCounter.vertexCount, allocWrite);
    }
    baseWrite = subgroupBroadcastFirst(baseWrite);

    if (wantWrite) {
        vertexIndex = baseWrite + rankWrite;
        doWrite = true;
    }
#else
    if (valid) atomicAdd(TriCounter.frameVertexCount, 1u);
    if (wantWrite) {
        vertexIndex = atomicAdd(TriCounter.vertexCount, 1u);
        doWrite = true;
    }
#endif


uint quadSlot = vertexIndex >> 2u;
uint corner = vertexIndex & 3u;

if (doWrite && quadSlot < uint(MAX_QUADS)) {
    vec3 rel = feetPos + cameraPositionFract;
    ivec3 block = ivec3(floor(rel + at_midBlock.xyz * (1.0 / 64.0))) + cameraPositionInt;
    ivec3 section = block >> 4;
    vec3 local = rel + vec3(cameraPositionInt - (section << 4));

    uint slot = rtSectionSlotChecked(section);
    uint flagBits = (corner == 0u)? ((isOpaque? 1u : 0u) | (isWater? 2u : 0u)) : 0u;

    uvec3 p = rtPackLocal(local);
    ivec2 base = rtQuadTexel(quadSlot) + rtCornerOffset(corner);

    imageStore(vertexPositions, base, uvec4(p.x | (p.y << 16u), p.z | (slot << 16u) | (flagBits << 30u), 0u, 0u));
    imageStore(vertexAttributes, base, uvec4(rtPackAttr(texcoord, glcolor.rgb, lightmap), 0u, 0u));
}