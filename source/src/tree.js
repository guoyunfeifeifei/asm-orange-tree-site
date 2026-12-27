import * as THREE from 'three';
import { gunzipSync } from 'fflate';
import { createBotanicalMaterials } from './shaders.js';

const VERTEX_FLOATS = 16;
const CHUNK_MATERIAL = {
  WOOD: 'wood', LEAF: 'leaf', CALX: 'leaf', FRUT: 'fruit', BLOS: 'blossom', BUDD: 'blossom',
};
const CHUNK_SHADOW = {
  WOOD: [true, true], LEAF: [true, true], CALX: [false, true], FRUT: [true, true],
  BLOS: [true, true], BUDD: [false, true],
};

/**
 * Parse the ORANGEA1 stream produced by build/treegen.exe and build a THREE.Group.
 * Nothing in this file generates botanical geometry: it only unpacks bytes.
 */
async function gunzipBuffer(gzBuf) {
  try {
    if (typeof DecompressionStream !== 'undefined') {
      const stream = new Response(gzBuf).body.pipeThrough(new DecompressionStream('gzip'));
      return await new Response(stream).arrayBuffer();
    }
  } catch (err) {
    console.warn('[orangEA] DecompressionStream failed, using fflate fallback', err);
  }
  const out = gunzipSync(new Uint8Array(gzBuf));
  return out.buffer.slice(out.byteOffset, out.byteOffset + out.byteLength);
}

async function fetchManifestParts(manifestUrl, manifest) {
  if (!manifest || manifest.encoding !== 'gzip-parts' || !Array.isArray(manifest.parts) || !manifest.parts.length) {
    throw new Error('unsupported tree manifest');
  }
  const base = new URL(manifestUrl, location.href);
  const parts = manifest.parts.map((p) => (typeof p === 'string' ? { file: p } : p));
  const buffers = await Promise.all(parts.map(async (p) => {
    const res = await fetch(new URL(p.file, base).href, { cache: 'force-cache' });
    if (!res.ok) throw new Error('tree part ' + p.file + ' HTTP ' + res.status);
    const buf = await res.arrayBuffer();
    if (p.bytes && buf.byteLength !== p.bytes) throw new Error('tree part ' + p.file + ' size mismatch');
    return buf;
  }));
  const total = buffers.reduce((s, b) => s + b.byteLength, 0);
  if (manifest.gzBytes && total !== manifest.gzBytes) throw new Error('gzip stream size mismatch: ' + total);
  const joined = new Uint8Array(total);
  let off = 0;
  for (const b of buffers) { joined.set(new Uint8Array(b), off); off += b.byteLength; }
  return joined.buffer;
}

/**
 * Load the assembly stream through a manifest (gzip parts) or directly (raw / .gz).
 * Every byte of geometry originates in public/tree.bin, written by build/treegen.exe.
 */
export async function loadTreeFromUrl(url, sharedUniforms) {
  const response = await fetch(url, { cache: 'force-cache' });
  if (!response.ok) throw new Error('tree manifest/stream HTTP ' + response.status);
  const resolved = new URL(response.url, location.href);
  const pathname = resolved.pathname;
  const contentEncoding = (response.headers.get('content-encoding') || '').toLowerCase();
  let buffer;
  if (/\.json$/.test(pathname)) {
    const manifest = await response.json();
    const gzBuf = await fetchManifestParts(resolved.href, manifest);
    const rawBuf = await gunzipBuffer(gzBuf);
    if (manifest.rawBytes && rawBuf.byteLength !== manifest.rawBytes) {
      throw new Error('assembled stream size mismatch: ' + rawBuf.byteLength + ' vs ' + manifest.rawBytes);
    }
    buffer = rawBuf;
  } else if (/\.gz$/.test(pathname) && contentEncoding !== 'gzip') {
    buffer = await gunzipBuffer(await response.arrayBuffer());
  } else {
    buffer = await response.arrayBuffer();
  }
  return buildTreeFromBuffer(buffer, sharedUniforms);
}

export function buildTreeFromBuffer(buffer, sharedUniforms) {
  const dv = new DataView(buffer);
  const magic = String.fromCharCode(dv.getUint8(0), dv.getUint8(1), dv.getUint8(2), dv.getUint8(3), dv.getUint8(4), dv.getUint8(5), dv.getUint8(6), dv.getUint8(7));
  if (magic !== 'ORANGEA1') throw new Error('Not an ORANGEA1 stream: ' + magic);
  const version = dv.getUint32(8, true);
  const seed = dv.getUint32(12, true);
  const chunkCount = dv.getUint32(16, true);
  const materials = createBotanicalMaterials(sharedUniforms);
  const group = new THREE.Group();
  group.name = 'OrangeTree_AsmGenerated';
  const meshes = [];
  const chunks = [];
  let stats = new Array(16).fill(0);
  let anchors = { fruit: [1.9, 2.6, 1.5], blossom: [2.5, 3.3, 0.7], crown: [0.05, 3.12, 0], trunk: [0.02, 0.25, 0] };
  let totalTris = 0;
  let totalVerts = 0;

  let offset = 24;
  for (let c = 0; c < chunkCount; c++) {
    if (offset + 16 > buffer.byteLength) throw new Error('truncated chunk table');
    const id = String.fromCharCode(dv.getUint8(offset), dv.getUint8(offset + 1), dv.getUint8(offset + 2), dv.getUint8(offset + 3));
    const vcount = dv.getUint32(offset + 4, true);
    const icount = dv.getUint32(offset + 8, true);
    const dataBytes = dv.getUint32(offset + 12, true);
    const payloadStart = offset + 16;
    const payloadEnd = payloadStart + dataBytes;

    if (id === 'STAT') {
      for (let i = 0; i < 16; i++) stats[i] = dv.getUint32(payloadStart + i * 4, true);
    } else if (id === 'ANCH') {
      anchors = {
        fruit: [dv.getFloat32(payloadStart, true), dv.getFloat32(payloadStart + 4, true), dv.getFloat32(payloadStart + 8, true)],
        blossom: [dv.getFloat32(payloadStart + 12, true), dv.getFloat32(payloadStart + 16, true), dv.getFloat32(payloadStart + 20, true)],
        crown: [dv.getFloat32(payloadStart + 24, true), dv.getFloat32(payloadStart + 28, true), dv.getFloat32(payloadStart + 32, true)],
        trunk: [dv.getFloat32(payloadStart + 36, true), dv.getFloat32(payloadStart + 40, true), dv.getFloat32(payloadStart + 44, true)],
      };
    } else if (vcount > 0) {
      if (payloadStart % 4 !== 0) throw new Error('unaligned payload');
      const f32 = new Float32Array(buffer, payloadStart, vcount * VERTEX_FLOATS);
      const position = new Float32Array(vcount * 3);
      const normal = new Float32Array(vcount * 3);
      const aUv = new Float32Array(vcount * 2);
      const aTint = new Float32Array(vcount * 3);
      const aAux = new Float32Array(vcount * 4);
      for (let i = 0; i < vcount; i++) {
        const s = i * VERTEX_FLOATS;
        position[i * 3] = f32[s]; position[i * 3 + 1] = f32[s + 1]; position[i * 3 + 2] = f32[s + 2];
        normal[i * 3] = f32[s + 3]; normal[i * 3 + 4] = f32[s + 4]; normal[i * 3 + 5] = f32[s + 5];
        aUv[i * 2] = f32[s + 6]; aUv[i * 2 + 1] = f32[s + 7];
        aTint[i * 3] = f32[s + 8]; aTint[i * 3 + 1] = f32[s + 9]; aTint[i * 3 + 2] = f32[s + 10];
        aAux[i * 4] = f32[s + 11]; aAux[i * 4 + 1] = f32[s + 12]; aAux[i * 4 + 2] = f32[s + 13]; aAux[i * 4 + 3] = f32[s + 14];
      }
      const geometry = new THREE.BufferGeometry();
      geometry.setAttribute('position', new THREE.BufferAttribute(position, 3));
      geometry.setAttribute('normal', new THREE.BufferAttribute(normal, 3));
      geometry.setAttribute('aUv', new THREE.BufferAttribute(aUv, 2));
      geometry.setAttribute('aTint', new THREE.BufferAttribute(aTint, 3));
      geometry.setAttribute('aAux', new THREE.BufferAttribute(aAux, 4));
      const indices = new Uint32Array(buffer.slice(payloadStart + vcount * 64, payloadStart + vcount * 64 + icount * 4));
      geometry.setIndex(new THREE.BufferAttribute(indices, 1));
      geometry.computeBoundingSphere();
      geometry.computeBoundingBox();

      const material = materials[CHUNK_MATERIAL[id]];
      if (!material) throw new Error('unknown chunk ' + id);
      const mesh = new THREE.Mesh(geometry, material);
      mesh.name = 'asm_' + id;
      const sh = CHUNK_SHADOW[id] || [true, true];
      mesh.castShadow = sh[0];
      mesh.receiveShadow = sh[1];
      mesh.frustumCulled = true;
      mesh.matrixAutoUpdate = false;
      mesh.updateMatrix();
      group.add(mesh);
      meshes.push(mesh);

      const tris = Math.floor(icount / 3);
      totalTris += tris;
      totalVerts += vcount;
      chunks.push({ id, vcount, icount, tris, bytes: dataBytes });
    }
    offset = payloadEnd;
  }

  group.updateMatrixWorld(true);
  return {
    group, meshes, chunks, stats, anchors, materials, seed, version, chunkCount,
    totalTris, totalVerts, bytesTotal: buffer.byteLength,
    leafHanging: Math.max(0, stats[1] - stats[7]),
    fruitHanging: Math.max(0, stats[2] - stats[8]),
  };
}
