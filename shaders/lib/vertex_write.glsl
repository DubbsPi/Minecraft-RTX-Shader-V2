bool doWrite = false;
uint quadSlot = 0u;
uint corner = uint(gl_VertexID) & 3u;

bool wantWrite = valid && TriCounter.captureFlag != 0u;

#ifdef USE_SUBGROUPS
    uvec4 ballotValid = subgroupBallot(valid);
    uvec4 ballotStat = subgroupBallot(wantWrite && !dynamicWrite);
    uvec4 ballotDyn = subgroupBallot(wantWrite &&  dynamicWrite);

    uint totalValid = subgroupBallotBitCount(ballotValid);
    uint totalStat = subgroupBallotBitCount(ballotStat);
    uint totalDyn = subgroupBallotBitCount(ballotDyn);

    uint rankStat = subgroupBallotExclusiveBitCount(ballotStat);
    uint rankDyn = subgroupBallotExclusiveBitCount(ballotDyn);

    // Round to 4 so there isn't 3/4 of a quad
    uint allocStat = (totalStat + 3u) & ~3u;
    uint allocDyn  = (totalDyn  + 3u) & ~3u;

    uint baseStat = 0u;
    uint baseDyn  = 0u;
    if (subgroupElect()) {
        if (totalValid > 0u) atomicAdd(TriCounter.frameVertexCount, totalValid);
        if (allocStat > 0u) baseStat = atomicAdd(TriCounter.vertexCount, allocStat);
        if (allocDyn > 0u) baseDyn = atomicAdd(TriCounter.dynamicVertexCount, allocDyn);
    }
    baseStat = subgroupBroadcastFirst(baseStat);
    baseDyn = subgroupBroadcastFirst(baseDyn);

    if (wantWrite) {
        uint vertexIndex = dynamicWrite? (baseDyn + rankDyn) : (baseStat + rankStat);
        quadSlot = vertexIndex >> 2u;
        corner = vertexIndex & 3u;
        doWrite = true;
    }
#else
    if (valid) atomicAdd(TriCounter.frameVertexCount, 1u);
    if (wantWrite) {
        uint vertexIndex;
        //if (dynamicWrite) vertexIndex = atomicAdd(TriCounter.dynamicVertexCount, 1u);
        /*else*/ vertexIndex = atomicAdd(TriCounter.vertexCount, 1u);
        quadSlot = vertexIndex >> 2u;
        corner = vertexIndex & 3u;
        doWrite = true;
    }
#endif

if (doWrite && quadSlot < uint(MAX_QUADS)) {
    ivec2 base = ivec2(int(quadSlot % TRIS_PER_ROW), int(quadSlot / TRIS_PER_ROW)) * 2;
    ivec2 offset = ivec2(int(corner & 1u), int(corner >> 1u));

    uint opaqueBit = (!dynamicWrite && corner == 0u && isOpaque)? 1u : 0u;
    
    //if (dynamicWrite) imageStore(dynamicVertexPositions, base + offset, uvec4(packPos(feetPos, 0u), 0u, 0u));
    /*else*/ imageStore(vertexPositions, base + offset, uvec4(packPos(feetPos, opaqueBit), 0u, 0u));
    
    /*if (dynamicWrite) {
        imageStore(dynamicVertexAttributes, base + offset, uvec4(packAttributes(texcoord, glcolor, lightmap), 0u, 0u));
        if (vIsWater < 0.5) Slots.entitySlots[quadSlot] = assignedSlot;
    } else*/ imageStore(vertexAttributes, base + offset, uvec4(packAttributes(texcoord, glcolor, lightmap), 0u, 0u));
}