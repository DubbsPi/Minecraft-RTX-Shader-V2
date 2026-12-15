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
    ivec3 section = blockPos >> 4;
    vec3 local = rel + vec3(cameraPositionInt - (section << 4));

    uint slot = rtSectionSlotChecked(section);
    uint flagBits = (corner == 0u)? ((isOpaque? 1u : 0u) | (isWater? 2u : 0u)) : 0u;
    if (slot < RT_SECTION_COUNT && corner == 0u) {
        uint toBeHashed = uint(at_midBlock.x + at_midBlock.y * 1259.3 + at_midBlock.z * 7915.5) & 0xFFFFu;
        atomicXor(TriCounter.sectionHashes[slot], toBeHashed);
    }

    uvec3 p = rtPackLocal(local);
    ivec2 base = rtQuadTexel(quadSlot) + rtCornerOffset(corner);

    imageStore(vertexPositions, base, uvec4(p.x | (p.y << 16u), p.z | (slot << 16u) | (flagBits << 30u), 0u, 0u));
    imageStore(vertexAttributes, base, uvec4(rtPackAttr(texcoord, glcolor.rgb, lightmap), 0u, 0u));
}