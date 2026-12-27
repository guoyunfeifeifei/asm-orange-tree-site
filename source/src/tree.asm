; =============================================================================
;  ORANGEA / ??  --  An Orange Tree, Grown in Pure x86-64 Assembly
;  ---------------------------------------------------------------------------
;  src/tree.asm  ?  NASM syntax  ?  Win64 ABI  ?  no C runtime, no libraries
;
;  Everything botanical in the viewer is produced here, byte by byte:
;    01  SKELETON   trunk, scaffold limbs, recursive branches, root system
;    02  WOOD       swept tube rings with flared base, fluting, lumps, bark UVs
;    03  LEAF       curved, folded, twisted leaf blades with veins coordinates
;    04  FRUIT      oblate rind spheres, calyx sepals, hanging stems
;    05  BLOSSOM    five waxy petals, stamens, pistils, buds
;  (Only the orange tree itself is generated and streamed.)
;
;  Output: a compact binary stream ("ORANGEA1") consumed by the WebGL viewer.
;  Build:  .\build.ps1      Run:  build\treegen.exe [seed] [out.bin]
; =============================================================================

default rel

extern GetStdHandle
extern GetCommandLineA
extern CreateFileA
extern WriteFile
extern SetFilePointer
extern CloseHandle
extern ExitProcess

global main

; -----------------------------------------------------------------------------
;  Vertex layout (64 bytes, 16 x float32)
; -----------------------------------------------------------------------------
%define V_PX   0
%define V_PY   4
%define V_PZ   8
%define V_NX   12
%define V_NY   16
%define V_NZ   20
%define V_U    24
%define V_V    28
%define V_CR   32
%define V_CG   36
%define V_CB   40
%define V_A0   44
%define V_A1   48
%define V_A2   52
%define V_A3   56
%define V_STRIDE 64

; Buffer descriptor layout (32 bytes)
%define BD_VBUF   0
%define BD_IBUF   8
%define BD_VCNT   16
%define BD_ICNT   24
%define BD_STRIDE 32

; Buffer ids
%define B_WOOD  0
%define B_LEAF  1
%define B_CALX  2
%define B_FRUIT 3
%define B_BLOS  4
%define B_BUDD  5
%define B_TURF  6
%define B_FLWR  7

; Branch parameter struct (64 bytes)
%define BP_X     0
%define BP_Y     4
%define BP_Z     8
%define BP_DX    12
%define BP_DY    16
%define BP_DZ    20
%define BP_LEN   24
%define BP_R0    28
%define BP_R1    32
%define BP_SIDES 36
%define BP_BEND  40
%define BP_TROP  44
%define BP_LEVEL 48
%define BP_AZ    52
%define BP_SEED  56
%define BP_FLAGS 60

; Leaf / petal parameters (global scratch, 80 bytes)
%define LP_LEN   0
%define LP_WID   4
%define LP_DROOP 8
%define LP_TWIST 12
%define LP_FOLD  16
%define LP_ARCH  20
%define LP_WAVE  24
%define LP_CR    28
%define LP_CG    32
%define LP_CB    36
%define LP_A0    40
%define LP_A1    44
%define LP_A2    48
%define LP_A3    52
%define LP_KIND  56
%define LP_TR    60
%define LP_TG    64
%define LP_TB    68
%define LP_FLAG  72

; Fruit parameters (global scratch)
%define FP_CX    0
%define FP_CY    4
%define FP_CZ    8
%define FP_R     12
%define FP_SEED  16
%define FP_CR    20
%define FP_CG    24
%define FP_CB    28
%define FP_VAR   32
%define FP_RIPE  36
%define FP_PHASE 40

; Stamen parameters
%define ST_OX    0
%define ST_OY    4
%define ST_OZ    8
%define ST_DX    12
%define ST_DY    16
%define ST_DZ    20
%define ST_LEN   24
%define ST_R     28
%define ST_CR    32
%define ST_CG    36
%define ST_CB    40
%define ST_TIPR  44
%define ST_TIPG  48
%define ST_TIPB  52
%define ST_PHASE 56
%define ST_HEAD  60

; Canopy ellipsoid
%define CAN_CX   0.05
%define CAN_CY   3.22
%define CAN_CZ   0.00
%define CAN_RX   2.62
%define CAN_RY   2.14
%define CAN_RZ   2.62

%define FRUIT_CAP 150

; -----------------------------------------------------------------------------
;  Read-only constants
; -----------------------------------------------------------------------------
section .rodata
align 16
C_PI        dd 3.141592653589793
C_2PI       dd 6.283185307179586
C_HALFPI    dd 1.570796326794897
C_GOLD      dd 2.399963229728653
C_INV23     dd 0.00000011920928955078125   ; 1 / 2^23
C_1         dd 1.0
C_0         dd 0.0
C_HALF      dd 0.5
C_2         dd 2.0
C_3         dd 3.0
C_M1        dd -1.0
C_UPX       dd 0.0
C_UPY       dd 1.0
C_UPZ       dd 0.0
C_XAX       dd 1.0
C_YAX       dd 0.0
C_ZAX       dd 0.0
C_EPS       dd 0.0000001
C_ROOTY     dd 0.62
C_EARTH     dd 0.01

; file magic, header fields
FILE_MAGIC  db "ORANGEA1"
FILE_VER    dd 1
FILE_RES    dd 0

; chunk ids (written as raw 4 bytes)
CHK_WOOD    db "WOOD"
CHK_LEAF    db "LEAF"
CHK_CALX    db "CALX"
CHK_FRUIT   db "FRUT"
CHK_BLOS    db "BLOS"
CHK_BUDD    db "BUDD"
CHK_TURF    db "TURF"
CHK_FLWR    db "FLWR"
CHK_STAT    db "STAT"
CHK_ANCH    db "ANCH"

CHUNK_IDS:
    db "WOOD", "LEAF", "CALX", "FRUT", "BLOS", "BUDD", "TURF", "FLWR"

DEFAULT_OUT db "dist\tree.bin", 0

; leaf blade row parameter u
align 16
LEAF_ROWS dd 0.02, 0.10, 0.22, 0.36, 0.50, 0.64, 0.78, 0.89, 0.96, 0.995
LEAF_COLS dd -1.0, -0.5, 0.0, 0.5, 1.0
LEAF_EF1 dd 1.0, 0.4061262, 0.0, 0.4061262, 1.0
LEAF_EF2 dd 1.0, 0.1894646, 0.0, 0.1894646, 1.0
LEAF_V2   dd 1.0, 0.25, 0.0, 0.25, 1.0

; trunk fork schedule (7 branches, last is central leader)
align 16
TRUNK_T      dd 0.52, 0.59, 0.66, 0.73, 0.80, 0.88, 0.66
TRUNK_AZ     dd 0.30, 1.35, 2.38, 3.42, 4.46, 5.48, 0.92
TRUNK_POLAR  dd 1.08, 1.00, 1.12, 0.94, 1.04, 0.88, 0.16
TRUNK_LEN    dd 2.72, 2.70, 2.66, 2.62, 2.55, 2.46, 2.58
TRUNK_RFRAC  dd 0.74, 0.73, 0.74, 0.75, 0.76, 0.77, 0.88
TRUNK_TROP   dd -0.035, -0.035, -0.045, -0.04, -0.05, -0.045, -0.02

; per-level constants: sides, bend, tropism, length factor, pitch, start t, count, step target
align 16
LV_SIDES     dd 22, 14, 12, 10, 7, 6
LV_BEND      dd 0.22, 0.25, 0.33, 0.42, 0.52, 0.48
LV_TROP      dd 0.03, -0.020, -0.032, -0.065, -0.195, -0.50
LV_LENF      dd 0.0, 0.62, 0.60, 0.58, 0.0, 0.0
LV_PITCH     dd 0.0, 0.82, 0.86, 0.84, 0.0, 0.0
LV_TSTART    dd 0.0, 0.24, 0.26, 0.28, 0.0, 0.0
LV_COUNT     dd 0, 6, 6, 5, 0, 0
LV_STEP      dd 0.11, 0.17, 0.15, 0.13, 0.105, 0.16
LV_TEND      dd 1.0, 0.94, 0.94, 0.94, 0.94, 0.94
LV_OLD       dd 1.0, 1.0, 0.45, 0.22, 0.08, 0.95
LV_FRUITP    dd 0.0, 0.0, 0.070, 0.095, 0.045, 0.0

; view direction used to choose the hero fruit / blossom for macro views
DIRVIEW_X   dd 0.46
DIRVIEW_Y   dd 0.24
DIRVIEW_Z   dd 0.86

; -----------------------------------------------------------------------------
;  Writable globals
; -----------------------------------------------------------------------------
section .data
align 8
HANDLE      dq 0
RNGSTATE    dq 0
SEED_VAL    dq 0
CHUNKCNT    dd 0
OUTPATH_PTR dq 0
CUR         dq BUF_DESC
FRUIT_BEST  dd -1.0
BLOS_BEST   dd -1.0
BRANCH_CTR  dd 0
LEAF_CTR    dd 0
FRUIT_CTR   dd 0
BLOS_CTR    dd 0
BUD_CTR     dd 0
TURF_CTR    dd 0
FLWR_CTR    dd 0
FALLEN_LEAF_CTR dd 0
FALLEN_FRUIT_CTR dd 0
CALX_CTR    dd 0
PETAL_CTR   dd 0

align 8
BUF_DESC:
    dq VB_WOOD,  IB_WOOD,  0, 0
    dq VB_LEAF,  IB_LEAF,  0, 0
    dq VB_CALX,  IB_CALX,  0, 0
    dq VB_FRUIT, IB_FRUIT, 0, 0
    dq VB_BLOS,  IB_BLOS,  0, 0
    dq VB_BUDD,  IB_BUDD,  0, 0
    dq VB_TURF,  IB_TURF,  0, 0
    dq VB_FLWR,  IB_FLWR,  0, 0

align 16
TMPV        times 16 dd 0
LEAFP       times 20 dd 0
FRUITP      times 16 dd 0
STAMENP     times 16 dd 0
WROTE       dq 0

; anchors & stats emitted to the stream
align 16
ANCH_DATA   times 16 dd 0
STAT_DATA   times 16 dd 0
FRUIT_SPOTS times 4*FRUIT_CAP dd 0

; chunk payload scratch (header + stat/anch)
align 8
CHUNK_HDR   times 4 dd 0
ANCH_HDR    times 4 dd 0

section .bss
align 16
VB_WOOD     resb 25165824
IB_WOOD     resb 8388608
VB_LEAF     resb 58720256
IB_LEAF     resb 16777216
VB_CALX     resb 4194304
IB_CALX     resb 2097152
VB_FRUIT    resb 12582912
IB_FRUIT    resb 4194304
VB_BLOS     resb 12582912
IB_BLOS     resb 8388608
VB_BUDD     resb 4194304
IB_BUDD     resb 2097152
VB_TURF     resb 25165824
IB_TURF     resb 8388608
VB_FLWR     resb 4194304
IB_FLWR     resb 2097152

; =============================================================================
;  SECTION 1 ? Scalar math, random numbers, tiny vector library
; =============================================================================

section .text

; -----------------------------------------------------------------------------
;  rng_next: xorshift64* (Marsaglia / Vigna).  Returns eax = output high word.
;  Preserves rbx, rbp, r12-r15. Clobbers rdx.
; -----------------------------------------------------------------------------
rng_next:
    mov rax, [RNGSTATE]
    mov rdx, rax
    shr rdx, 12
    xor rax, rdx
    mov rdx, rax
    shl rdx, 25
    xor rax, rdx
    mov rdx, rax
    shr rdx, 27
    xor rax, rdx
    mov [RNGSTATE], rax
    mov rdx, 0x2545F4914F6CDD1D
    imul rax, rdx
    shr rax, 32
    ret

; uniform float in [0,1) -> xmm0
rand01:
    call rng_next
    shr eax, 9
    cvtsi2ss xmm0, eax
    mulss xmm0, [C_INV23]
    ret

; uniform range [lo,hi), lo=xmm0, hi=xmm1 -> xmm0
rand_range:
    sub rsp, 24
    movss [rsp], xmm0
    movss [rsp+4], xmm1
    call rand01
    movss xmm1, [rsp+4]
    subss xmm1, [rsp]
    mulss xmm0, xmm1
    addss xmm0, [rsp]
    add rsp, 24
    ret

; -----------------------------------------------------------------------------
;  x87 transcendental helpers (float in, float out)
; -----------------------------------------------------------------------------
sinf:
    sub rsp, 16
    movss [rsp], xmm0
    fld dword [rsp]
    fsin
    fstp dword [rsp]
    movss xmm0, [rsp]
    add rsp, 16
    ret

cosf:
    addss xmm0, [C_HALFPI]
    jmp sinf

; atan2f(y=xmm0, x=xmm1) -> xmm0
atan2f:
    sub rsp, 24
    movss [rsp], xmm0
    movss [rsp+4], xmm1
    fld dword [rsp]
    fld dword [rsp+4]
    fpatan
    fstp dword [rsp+8]
    movss xmm0, [rsp+8]
    add rsp, 24
    ret

; powf(x=xmm0, y=xmm1) -> xmm0, computed as 2^(y*log2(x)) in 80-bit x87
powf:
    sub rsp, 24
    movss [rsp], xmm0
    movss [rsp+4], xmm1
    xorps xmm2, xmm2
    ucomiss xmm0, xmm2
    jbe .zero
    fld dword [rsp+4]
    fld dword [rsp]
    fyl2x
    fld st0
    frndint
    fsub st1, st0
    fxch st1
    f2xm1
    fld1
    faddp st1, st0
    fscale
    fstp st1
    fstp dword [rsp+8]
    movss xmm0, [rsp+8]
    add rsp, 24
    ret
.zero:
    xorps xmm0, xmm0
    add rsp, 24
    ret

; -----------------------------------------------------------------------------
;  Vector helpers.  Vec3 = 3 consecutive float32 (12 bytes).
;  vec_norm(rdi=ptr): normalise in place.  If length < eps -> (0,1,0).
; -----------------------------------------------------------------------------
vec_norm:
    movss xmm0, [rdi]
    movss xmm1, [rdi+4]
    movss xmm2, [rdi+8]
    movaps xmm3, xmm0
    mulss xmm3, xmm3
    movaps xmm4, xmm1
    mulss xmm4, xmm4
    addss xmm3, xmm4
    movaps xmm4, xmm2
    mulss xmm4, xmm4
    addss xmm3, xmm4          ; len^2
    sqrtss xmm3, xmm3
    ucomiss xmm3, [C_EPS]
    jb .degenerate
    divss xmm0, xmm3
    divss xmm1, xmm3
    divss xmm2, xmm3
    movss [rdi], xmm0
    movss [rdi+4], xmm1
    movss [rdi+8], xmm2
    ret
.degenerate:
    mov dword [rdi], 0
    mov dword [rdi+4], 0x3f800000
    mov dword [rdi+8], 0
    ret

; vec_cross(rdi=out, rsi=a, rdx=b); out may alias a or b? we read all first, safe.
vec_cross:
    movss xmm0, [rsi+4]
    mulss xmm0, [rdx+8]
    movss xmm1, [rsi+8]
    mulss xmm1, [rdx+4]
    subss xmm0, xmm1
    movss [rdi], xmm0
    movss xmm0, [rsi+8]
    mulss xmm0, [rdx]
    movss xmm1, [rsi]
    mulss xmm1, [rdx+8]
    subss xmm0, xmm1
    movss [rdi+4], xmm0
    movss xmm0, [rsi]
    mulss xmm0, [rdx+4]
    movss xmm1, [rsi+4]
    mulss xmm1, [rdx]
    subss xmm0, xmm1
    movss [rdi+8], xmm0
    ret

; vec_dot(rdi=a, rsi=b) -> xmm0
vec_dot:
    movss xmm0, [rdi]
    mulss xmm0, [rsi]
    movss xmm1, [rdi+4]
    mulss xmm1, [rsi+4]
    addss xmm0, xmm1
    movss xmm1, [rdi+8]
    mulss xmm1, [rsi+8]
    addss xmm0, xmm1
    ret

; frame_from_dir(rdi=dir, rsi=u_out, rdx=v_out)
;   u = normalise(dir x ref), v = dir x u.  Keeps u,v perpendicular to dir.
frame_from_dir:
    push rbx
    push r12
    push r13
    mov rbx, rdi               ; dir
    mov r12, rsi               ; u_out
    mov r13, rdx               ; v_out
    movss xmm0, [rbx+4]
    andps xmm0, [ABS_MASK]     ; |dir.y|
    ucomiss xmm0, [C_092]
    ja .use_x
    ; u = dir x up = (-dz, 0, dx)
    movss xmm0, [rbx+8]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [r12], xmm1
    mov dword [r12+4], 0
    movss xmm0, [rbx]
    movss [r12+8], xmm0
    jmp .norm
.use_x:
    ; u = dir x X = (0, dz, -dy)
    mov dword [r12], 0
    movss xmm0, [rbx+8]
    movss [r12+4], xmm0
    movss xmm0, [rbx+4]
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss [r12+8], xmm1
.norm:
    mov rdi, r12
    call vec_norm
    ; v = dir x u
    mov rdi, r13
    mov rsi, rbx
    mov rdx, r12
    call vec_cross
    pop r13
    pop r12
    pop rbx
    ret

section .rodata
align 16
ABS_MASK    times 4 dd 0x7fffffff
C_092       dd 0.92

section .text

; rand_unit(rdi=out vec3): uniform direction on unit sphere (y is up axis)
rand_unit:
    push rbx
    mov rbx, rdi
    ; y = 2*r - 1
    call rand01
    addss xmm0, xmm0
    subss xmm0, [C_1]
    movss [rbx+4], xmm0
    ; s = sqrt(1 - y^2)
    movaps xmm1, xmm0
    mulss xmm1, xmm1
    movss xmm2, [C_1]
    subss xmm2, xmm1
    xorps xmm3, xmm3
    ucomiss xmm2, xmm3
    jae .ok
    xorps xmm2, xmm2
.ok:
    sqrtss xmm2, xmm2
    sub rsp, 24
    movss [rsp], xmm2
    call rand01
    mulss xmm0, [C_2PI]
    movss [rsp+4], xmm0
    call sinf
    mulss xmm0, [rsp]          ; sin * s
    movss [rbx+8], xmm0
    movss xmm0, [rsp+4]
    call cosf
    mulss xmm0, [rsp]
    movss [rbx], xmm0
    add rsp, 24
    pop rbx
    ret

; rand_perp_vec(rdi=out, rsi=u, rdx=v, xmm0=angle)
rand_perp_vec:
    push rbx
    push r12
    push r13
    sub rsp, 40
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    movss [rsp], xmm0
    call sinf
    movss [rsp+4], xmm0
    movss xmm0, [rsp]
    call cosf
    movss [rsp+8], xmm0
    ; out = u*cos + v*sin
    movss xmm0, [r12]
    mulss xmm0, [rsp+8]
    movss xmm1, [r13]
    mulss xmm1, [rsp+4]
    addss xmm0, xmm1
    movss [rbx], xmm0
    movss xmm0, [r12+4]
    mulss xmm0, [rsp+8]
    movss xmm1, [r13+4]
    mulss xmm1, [rsp+4]
    addss xmm0, xmm1
    movss [rbx+4], xmm0
    movss xmm0, [r12+8]
    mulss xmm0, [rsp+8]
    movss xmm1, [r13+8]
    mulss xmm1, [rsp+4]
    addss xmm0, xmm1
    movss [rbx+8], xmm0
    add rsp, 40
    pop r13
    pop r12
    pop rbx
    ret

; canopy_q(rcx=pos ptr) -> xmm0 ellipsoid metric (1.0 on crown shell)
canopy_q:
    movss xmm0, [rcx]
    subss xmm0, [C_CAN_CX]
    mulss xmm0, [C_INV_RX]
    mulss xmm0, xmm0
    movss xmm1, [rcx+4]
    subss xmm1, [C_CAN_CY]
    mulss xmm1, [C_INV_RY]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [rcx+8]
    subss xmm1, [C_CAN_CZ]
    mulss xmm1, [C_INV_RZ]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    ret

section .rodata
C_CAN_CX dd CAN_CX
C_CAN_CY dd CAN_CY
C_CAN_CZ dd CAN_CZ
C_INV_RX dd 0.38167939
C_INV_RY dd 0.46728972
C_INV_RZ dd 0.38167939
section .text

; =============================================================================
;  SECTION 2 ? Buffers, vertex / index commit, chunk writer, Win32 file I/O
; =============================================================================

; select_desc(edi=index) -> CUR points at descriptor
select_desc:
    mov edi, edi
    shl rdi, 5
    lea rax, [BUF_DESC]
    add rax, rdi
    mov [CUR], rax
    ret

; vtx_commit: append TMPV (64 bytes) to current buffer
vtx_commit:
    mov rax, [CUR]
    mov rcx, [rax+BD_VCNT]
    mov rdx, [rax+BD_VBUF]
    shl rcx, 6
    add rdx, rcx
    movups xmm0, [TMPV]
    movups xmm1, [TMPV+16]
    movups xmm2, [TMPV+32]
    movups xmm3, [TMPV+48]
    movups [rdx], xmm0
    movups [rdx+16], xmm1
    movups [rdx+32], xmm2
    movups [rdx+48], xmm3
    inc qword [rax+BD_VCNT]
    ret

; tri_commit(edi=a, esi=b, edx=c)
tri_commit:
    push rcx
    push r8
    push r9
    push r10
    push r11
    mov rax, [CUR]
    mov rcx, [rax+BD_ICNT]
    mov r8, [rax+BD_IBUF]
    mov [r8+rcx*4], edi
    mov [r8+rcx*4+4], esi
    mov [r8+rcx*4+8], edx
    add rcx, 3
    mov [rax+BD_ICNT], rcx
    pop r11
    pop r10
    pop r9
    pop r8
    pop rcx
    ret

; file_write(rcx=buffer, rdx=length)
file_write:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    mov r8, rdx
    mov rdx, rcx
    mov rcx, [HANDLE]
    lea r9, [WROTE]
    mov qword [rsp+32], 0
    call WriteFile
    leave
    ret

; write_chunk(edi = chunk table index)
write_chunk:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    sub rsp, 48
    mov ebx, edi
    ; descriptor
    mov edi, ebx
    call select_desc
    mov r12, [CUR]
    mov edi, ebx
    call select_desc
    ; header: id (copy 4 bytes), vcount, icount, dataBytes
    lea rax, [CHUNK_IDS]
    mov eax, [rax + rbx*4]
    mov [CHUNK_HDR], eax
    mov eax, [r12+BD_VCNT]
    mov [CHUNK_HDR+4], eax
    mov ecx, [r12+BD_ICNT]
    mov [CHUNK_HDR+8], ecx
    ; dataBytes = vc*64 + ic*4
    shl rax, 6
    shl rcx, 2
    add rax, rcx
    mov [CHUNK_HDR+12], eax
    ; write header
    lea rcx, [CHUNK_HDR]
    mov edx, 16
    call file_write
    ; write vertices if any
    mov eax, [r12+BD_VCNT]
    test eax, eax
    jz .no_v
    mov rcx, [r12+BD_VBUF]
    mov edx, eax
    shl rdx, 6
    call file_write
.no_v:
    mov eax, [r12+BD_ICNT]
    test eax, eax
    jz .no_i
    mov rcx, [r12+BD_IBUF]
    mov edx, eax
    shl rdx, 2
    call file_write
.no_i:
    inc dword [CHUNKCNT]
    add rsp, 48
    pop r12
    pop rbx
    pop rbp
    ret

; raw_chunk(rdi=idptr, rsi=payloadptr, edx=payloadBytes)
raw_chunk:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 40
    mov ebx, [rdi]
    mov r12, rsi
    mov r13d, edx
    mov [CHUNK_HDR], ebx
    mov dword [CHUNK_HDR+4], 0
    mov dword [CHUNK_HDR+8], 0
    mov [CHUNK_HDR+12], r13d
    lea rcx, [CHUNK_HDR]
    mov edx, 16
    call file_write
    mov rcx, r12
    mov edx, r13d
    call file_write
    inc dword [CHUNKCNT]
    add rsp, 40
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; =============================================================================
;  PLACEHOLDER_MAIN
; =============================================================================


; =============================================================================
;  SECTION 3 ? Recursive branch generator (wood + attached leaves, fruit, bloom)
; =============================================================================
section .rodata
align 16
LV_COLOR    dd 0.54, 0.455, 0.355    ; 0 trunk
            dd 0.52, 0.445, 0.350    ; 1 scaffold
            dd 0.50, 0.465, 0.335    ; 2 secondary
            dd 0.48, 0.510, 0.335    ; 3 tertiary
            dd 0.46, 0.550, 0.330    ; 4 twig
            dd 0.36, 0.300, 0.230    ; 5 root
C_TRUNK_R0  dd 0.215
C_TRUNK_R1  dd 0.175
C_TRUNK_LEN dd 1.72

section .text

; Local frame offsets for grow_branch (rbp-relative, saved regs occupy -8..-40)
%define GB_POS     -56
%define GB_DIR     -72
%define GB_U       -88
%define GB_V       -104
%define GB_T0      -120
%define GB_T1      -136
%define GB_T2      -152
%define GB_CHILD   -216
%define GB_PREV    -220
%define GB_RING    -224
%define GB_STEPS   -228
%define GB_LEVEL   -236
%define GB_SIDES   -240
%define GB_SPWN    -244
%define GB_SPCNT   -248
%define GB_SPSTEP  -252
%define GB_ENDT    -256
%define GB_STEPW   -260
%define GB_SW      -264
%define GB_RADW    -268
%define GB_SPITCH  -272
%define GB_SLEN    -276
%define GB_TNOW    -280
%define GB_SEEDL   -284
%define GB_BASEAZ  -288
%define GB_TMPI    -292
%define GB_FPROB   -296
%define GB_MASK    -300
%define GB_COLR    -304
%define GB_COLG    -308
%define GB_COLB    -312
%define GB_LEAFCNT -316
%define GB_OLDA    -320
%define GB_LENL    -324
%define GB_ORIGR0  -328
%define GB_R1L     -332
%define GB_SIDEF   -336
%define GB_ANG     -340
%define GB_COS     -344
%define GB_SIN     -348
%define GB_MOSS    -352
%define GB_TMPF    -356
%define GB_FRAME   328

; -----------------------------------------------------------------------------
;  grow_branch(rcx = BranchParams*)
;  Sweeps one branch tube, then recursively hangs child branches, leaves,
;  fruit and blossom clusters off it. Preserves callee-saved registers.
;  Register roles inside: r13d = ring index, r14d = sides, r15d = steps.
; -----------------------------------------------------------------------------
grow_branch:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, GB_FRAME
    inc dword [BRANCH_CTR]

    ; ---- copy parameters into frame -----------------------------------------
    mov eax, [rcx+BP_X]
    mov [rbp+GB_POS], eax
    mov eax, [rcx+BP_Y]
    mov [rbp+GB_POS+4], eax
    mov eax, [rcx+BP_Z]
    mov [rbp+GB_POS+8], eax
    mov eax, [rcx+BP_DX]
    mov [rbp+GB_DIR], eax
    mov eax, [rcx+BP_DY]
    mov [rbp+GB_DIR+4], eax
    mov eax, [rcx+BP_DZ]
    mov [rbp+GB_DIR+8], eax
    mov eax, [rcx+BP_LEN]
    mov [rbp+GB_LENL], eax
    mov eax, [rcx+BP_R0]
    mov [rbp+GB_ORIGR0], eax
    mov [rbp+GB_RADW], eax
    mov eax, [rcx+BP_R1]
    mov [rbp+GB_R1L], eax
    mov eax, [rcx+BP_SIDES]
    mov [rbp+GB_SIDES], eax
    mov r14d, eax
    cvtsi2ss xmm0, eax
    movss [rbp+GB_SIDEF], xmm0
    mov eax, [rcx+BP_LEVEL]
    mov [rbp+GB_LEVEL], eax
    mov eax, [rcx+BP_SEED]
    mov [rbp+GB_SEEDL], eax
    mov eax, [rcx+BP_AZ]
    mov [rbp+GB_BASEAZ], eax
    mov dword [rbp+GB_MASK], 0
    mov dword [rbp+GB_LEAFCNT], 0
    mov dword [rbp+GB_PREV], 0
    mov dword [rbp+GB_SPCNT], 0
    mov dword [rbp+GB_SPWN], 0x40000000       ; 2.0 = spawn disabled
    mov dword [rbp+GB_FPROB], 0

    ; ---- number of rings from per-level step target --------------------------
    mov eax, [rbp+GB_LEVEL]
    lea rdx, [LV_STEP]
    movss xmm0, [rdx+rax*4]
    movss xmm1, [rbp+GB_LENL]
    divss xmm1, xmm0
    cvtss2si r15d, xmm1
    inc r15d
    cmp r15d, 3
    jge .gb_chk_hi
    mov r15d, 3
.gb_chk_hi:
    cmp r15d, 28
    jle .gb_chk_done
    mov r15d, 28
.gb_chk_done:
    mov [rbp+GB_STEPS], r15d
    cvtsi2ss xmm0, r15d
    movss xmm1, [rbp+GB_LENL]
    divss xmm1, xmm0
    movss [rbp+GB_STEPW], xmm1

    ; ---- fruit probability & child spawn schedule ----------------------------
    mov eax, [rbp+GB_LEVEL]
    lea rdx, [LV_FRUITP]
    movss xmm0, [rdx+rax*4]
    movss [rbp+GB_FPROB], xmm0
    cmp eax, 1
    jl .gb_cfg_done
    cmp eax, 3
    jg .gb_cfg_done
    lea rdx, [LV_PITCH]
    movss xmm0, [rdx+rax*4]
    movss [rbp+GB_SPITCH], xmm0
    lea rdx, [LV_LENF]
    movss xmm0, [rdx+rax*4]
    movss [rbp+GB_SLEN], xmm0
    lea rdx, [LV_TSTART]
    movss xmm0, [rdx+rax*4]            ; tstart
    lea rdx, [LV_TEND]
    movss xmm1, [rdx+rax*4]            ; tend
    movss [rbp+GB_ENDT], xmm1
    lea rdx, [LV_COUNT]
    mov ecx, [rdx+rax*4]               ; count
    cvtsi2ss xmm2, ecx
    subss xmm1, xmm0                   ; range
    divss xmm1, xmm2
    movss [rbp+GB_SPSTEP], xmm1
    call rand01                        ; r
    movss xmm2, [rbp+GB_SPSTEP]
    mulss xmm2, [C_FRAC1]
    mulss xmm0, xmm2
    lea rdx, [LV_TSTART]
    mov eax, [rbp+GB_LEVEL]
    addss xmm0, [rdx+rax*4]
    movss [rbp+GB_SPWN], xmm0
.gb_cfg_done:

    ; random child azimuth phase for this branch
    call rand01
    mulss xmm0, [C_2PI]
    movss [rbp+GB_BASEAZ], xmm0

    ; initial frame
    lea rdi, [rbp+GB_DIR]
    lea rsi, [rbp+GB_U]
    lea rdx, [rbp+GB_V]
    call frame_from_dir

    xor r13d, r13d                     ; j = 0

; =============================================================================
;  RING LOOP
; =============================================================================
.gb_ring_loop:
    cmp r13d, r15d
    jg .gb_after_loop

    ; t = j / steps ; s = t * len
    cvtsi2ss xmm0, r13d
    cvtsi2ss xmm1, r15d
    divss xmm0, xmm1
    movss [rbp+GB_TNOW], xmm0
    mulss xmm0, [rbp+GB_LENL]
    movss [rbp+GB_SW], xmm0

    test r13d, r13d
    jz .gb_no_advance

    ; -------------------------------------------------------------------------
    ;  advance: random perpendicular wander + tropism
    ; -------------------------------------------------------------------------
    mov eax, [rbp+GB_LEVEL]
    lea rdx, [LV_BEND]
    movss xmm0, [rdx+rax*4]
    movss [rbp+GB_OLDA], xmm0
    call rand01
    mulss xmm0, [C_2PI]
    lea rdi, [rbp+GB_T0]
    lea rsi, [rbp+GB_U]
    lea rdx, [rbp+GB_V]
    call rand_perp_vec
    call rand01
    subss xmm0, [C_HALF]
    addss xmm0, xmm0
    mulss xmm0, [rbp+GB_OLDA]
    mulss xmm0, [rbp+GB_STEPW]
    mulss xmm0, [C_4]
    movss xmm1, [rbp+GB_T0]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR]
    movss [rbp+GB_DIR], xmm1
    movss xmm1, [rbp+GB_T0+4]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR+4]
    movss [rbp+GB_DIR+4], xmm1
    movss xmm1, [rbp+GB_T0+8]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR+8]
    movss [rbp+GB_DIR+8], xmm1
    ; tropism
    mov eax, [rbp+GB_LEVEL]
    lea rdx, [LV_TROP]
    movss xmm0, [rdx+rax*4]
    mulss xmm0, [rbp+GB_STEPW]
    addss xmm0, xmm0
    addss xmm0, [rbp+GB_DIR+4]
    movss [rbp+GB_DIR+4], xmm0
    lea rdi, [rbp+GB_DIR]
    call vec_norm

    ; pos += dir * step
    movss xmm0, [rbp+GB_STEPW]
    movss xmm1, [rbp+GB_DIR]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_POS]
    movss [rbp+GB_POS], xmm1
    movss xmm1, [rbp+GB_DIR+4]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_POS+4]
    movss [rbp+GB_POS+4], xmm1
    movss xmm1, [rbp+GB_DIR+8]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_POS+8]
    movss [rbp+GB_POS+8], xmm1

    ; -------------------------------------------------------------------------
    ;  crown containment (levels 1..4)
    ; -------------------------------------------------------------------------
    mov eax, [rbp+GB_LEVEL]
    test eax, eax
    jz .gb_frame_transport
    cmp eax, 4
    jg .gb_frame_transport
    lea rcx, [rbp+GB_POS]
    call canopy_q
    ucomiss xmm0, [C_088]
    jbe .gb_frame_transport
    movss [rbp+GB_OLDA], xmm0          ; q
    ; toCenter = normalize(center - pos) -> GB_T0
    movss xmm0, [C_CAN_CX]
    subss xmm0, [rbp+GB_POS]
    movss [rbp+GB_T0], xmm0
    movss xmm0, [C_CAN_CY]
    subss xmm0, [rbp+GB_POS+4]
    movss [rbp+GB_T0+4], xmm0
    movss xmm0, [C_CAN_CZ]
    subss xmm0, [rbp+GB_POS+8]
    movss [rbp+GB_T0+8], xmm0
    lea rdi, [rbp+GB_T0]
    call vec_norm
    ; pull = clamp((q-0.88)*1.2, 0, 0.38)
    movss xmm0, [rbp+GB_OLDA]
    subss xmm0, [C_088]
    mulss xmm0, [C_120]
    minss xmm0, [C_038]
    movss xmm1, [rbp+GB_T0]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR]
    movss [rbp+GB_DIR], xmm1
    movss xmm1, [rbp+GB_T0+4]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR+4]
    movss [rbp+GB_DIR+4], xmm1
    movss xmm1, [rbp+GB_T0+8]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR+8]
    movss [rbp+GB_DIR+8], xmm1
    ; q > 1: project pos back onto ellipsoid shell
    movss xmm0, [rbp+GB_OLDA]
    ucomiss xmm0, [C_1]
    jbe .gb_pull_only
    sqrtss xmm1, xmm0
    movss xmm2, [C_1]
    divss xmm2, xmm1
    movss xmm0, [rbp+GB_POS]
    subss xmm0, [C_CAN_CX]
    mulss xmm0, xmm2
    addss xmm0, [C_CAN_CX]
    movss [rbp+GB_POS], xmm0
    movss xmm0, [rbp+GB_POS+4]
    subss xmm0, [C_CAN_CY]
    mulss xmm0, xmm2
    addss xmm0, [C_CAN_CY]
    movss [rbp+GB_POS+4], xmm0
    movss xmm0, [rbp+GB_POS+8]
    subss xmm0, [C_CAN_CZ]
    mulss xmm0, xmm2
    addss xmm0, [C_CAN_CZ]
    movss [rbp+GB_POS+8], xmm0
    ; extra inward nudge
    movss xmm0, [C_038]
    movss xmm1, [rbp+GB_T0]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR]
    movss [rbp+GB_DIR], xmm1
    movss xmm1, [rbp+GB_T0+4]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR+4]
    movss [rbp+GB_DIR+4], xmm1
    movss xmm1, [rbp+GB_T0+8]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_DIR+8]
    movss [rbp+GB_DIR+8], xmm1
.gb_pull_only:
    lea rdi, [rbp+GB_DIR]
    call vec_norm
    ; soft floor
    movss xmm0, [rbp+GB_POS+4]
    ucomiss xmm0, [C_075]
    jae .gb_frame_transport
    movss xmm0, [rbp+GB_DIR+4]
    addss xmm0, [C_015]
    movss [rbp+GB_DIR+4], xmm0
    lea rdi, [rbp+GB_DIR]
    call vec_norm

.gb_frame_transport:
    ; U = normalize(U - dir*dot(U,dir)); V = dir x U
    lea rdi, [rbp+GB_U]
    lea rsi, [rbp+GB_DIR]
    call vec_dot
    movaps xmm3, xmm0
    movss xmm0, [rbp+GB_DIR]
    mulss xmm0, xmm3
    movss xmm1, [rbp+GB_U]
    subss xmm1, xmm0
    movss [rbp+GB_U], xmm1
    movss xmm0, [rbp+GB_DIR+4]
    mulss xmm0, xmm3
    movss xmm1, [rbp+GB_U+4]
    subss xmm1, xmm0
    movss [rbp+GB_U+4], xmm1
    movss xmm0, [rbp+GB_DIR+8]
    mulss xmm0, xmm3
    movss xmm1, [rbp+GB_U+8]
    subss xmm1, xmm0
    movss [rbp+GB_U+8], xmm1
    lea rdi, [rbp+GB_U]
    call vec_norm
    lea rdi, [rbp+GB_V]
    lea rsi, [rbp+GB_DIR]
    lea rdx, [rbp+GB_U]
    call vec_cross

.gb_no_advance:
    ; radius along the tube (linear taper)
    movss xmm0, [rbp+GB_R1L]
    subss xmm0, [rbp+GB_ORIGR0]
    mulss xmm0, [rbp+GB_TNOW]
    addss xmm0, [rbp+GB_ORIGR0]
    movss [rbp+GB_RADW], xmm0

    ; ---- ring tint, oldness, moss --------------------------------------------
    mov eax, [rbp+GB_LEVEL]
    imul ecx, eax, 12
    lea rdx, [LV_COLOR]
    movss xmm0, [rbp+GB_SEEDL]
    mulss xmm0, [C_016]
    addss xmm0, [C_92]                 ; seed tint 0.92..1.08
    movss xmm1, [rdx+rcx]
    mulss xmm1, xmm0
    movss [rbp+GB_COLR], xmm1
    movss xmm1, [rdx+rcx+4]
    mulss xmm1, xmm0
    movss [rbp+GB_COLG], xmm1
    movss xmm1, [rdx+rcx+8]
    mulss xmm1, xmm0
    movss [rbp+GB_COLB], xmm1
    lea rdx, [LV_OLD]
    movss xmm0, [rdx+rax*4]
    movss xmm1, [rbp+GB_SEEDL]
    mulss xmm1, [C_015]
    addss xmm1, [C_85]
    mulss xmm0, xmm1
    movss [rbp+GB_OLDA], xmm0
    mov dword [rbp+GB_MOSS], 0
    cmp eax, 5
    jne .gb_moss_trunk
    mov dword [rbp+GB_MOSS], 0x3f800000
    jmp .gb_moss_done
.gb_moss_trunk:
    test eax, eax
    jnz .gb_moss_done
    movss xmm0, [C_ROOTY]
    subss xmm0, [rbp+GB_POS+4]
    divss xmm0, [C_ROOTY]
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [C_1]
    movss [rbp+GB_MOSS], xmm0
.gb_moss_done:

    ; -------------------------------------------------------------------------
    ;  emit swept ring
    ; -------------------------------------------------------------------------
    mov rax, [CUR]
    mov eax, [rax+BD_VCNT]
    mov [rbp+GB_RING], eax
    xor ebx, ebx
.gb_k_loop:
    cmp ebx, r14d
    jg .gb_k_done

    cvtsi2ss xmm0, ebx
    mulss xmm0, [C_2PI]
    divss xmm0, [rbp+GB_SIDEF]
    movss [rbp+GB_ANG], xmm0
    call sinf
    movss [rbp+GB_SIN], xmm0
    movss xmm0, [rbp+GB_ANG]
    call cosf
    movss [rbp+GB_COS], xmm0

    ; radial T0 = cos*U + sin*V
    movss xmm0, [rbp+GB_COS]
    movss xmm1, [rbp+GB_SIN]
    movss xmm2, [rbp+GB_U]
    mulss xmm2, xmm0
    movss xmm3, [rbp+GB_V]
    mulss xmm3, xmm1
    addss xmm2, xmm3
    movss [rbp+GB_T0], xmm2
    movss xmm2, [rbp+GB_U+4]
    mulss xmm2, xmm0
    movss xmm3, [rbp+GB_V+4]
    mulss xmm3, xmm1
    addss xmm2, xmm3
    movss [rbp+GB_T0+4], xmm2
    movss xmm2, [rbp+GB_U+8]
    mulss xmm2, xmm0
    movss xmm3, [rbp+GB_V+8]
    mulss xmm3, xmm1
    addss xmm2, xmm3
    movss [rbp+GB_T0+8], xmm2

    movss xmm4, [rbp+GB_RADW]
    mov eax, [rbp+GB_LEVEL]
    test eax, eax
    jnz .gb_shape_non_trunk

    ; ---- trunk: root flare + buttress lobes + gnarly lumps ----
    movss xmm5, [C_ROOTY]
    subss xmm5, [rbp+GB_POS+4]
    divss xmm5, [C_070]
    xorps xmm6, xmm6
    maxss xmm5, xmm6
    minss xmm5, [C_125]
    sub rsp, 32
    ; flare = 1 + 0.78*d*d
    movaps xmm6, xmm5
    mulss xmm6, xmm6
    mulss xmm6, [C_078]
    addss xmm6, [C_1]                  ; flare
    movss [rsp], xmm6
    movss [rsp+4], xmm5                ; d
    ; lobe term = 0.11*d*(sin(5a+0.7) + 0.45*sin(8a-1.2))
    movss xmm0, [rbp+GB_ANG]
    mulss xmm0, [C_5]
    addss xmm0, [C_07]
    call sinf
    movss [rsp+8], xmm0
    movss xmm0, [rbp+GB_ANG]
    mulss xmm0, [C_8]
    subss xmm0, [C_12]
    call sinf
    mulss xmm0, [C_045]
    addss xmm0, [rsp+8]
    mulss xmm0, [rsp+4]
    mulss xmm0, [C_011]
    addss xmm0, [rsp]                  ; shape = flare + lobe term
    movss [rsp+12], xmm0
    ; lump = 1 + 0.05*sin(3a + y*2.3 + 0.4) + 0.03*sin(7a - y*2.6)
    movss xmm0, [rbp+GB_ANG]
    mulss xmm0, [C_3]
    movss xmm1, [rbp+GB_POS+4]
    mulss xmm1, [C_23]
    addss xmm0, xmm1
    addss xmm0, [C_04]
    call sinf
    movss [rsp+16], xmm0
    movss xmm0, [rbp+GB_ANG]
    mulss xmm0, [C_7]
    movss xmm1, [rbp+GB_POS+4]
    mulss xmm1, [C_26]
    subss xmm0, xmm1
    call sinf
    mulss xmm0, [C_003]
    movss xmm1, [rsp+16]
    mulss xmm1, [C_005]
    addss xmm1, xmm0
    addss xmm1, [C_1]
    mulss xmm1, [rsp+12]
    mulss xmm4, xmm1
    add rsp, 32
    jmp .gb_shape_done

.gb_shape_non_trunk:
    mov eax, [rbp+GB_LEVEL]
    cmp eax, 5
    je .gb_shape_root
    ; collar at branch base
    movss xmm7, [C_1]
    test eax, eax
    jz .gb_collar_done
    test r13d, r13d
    jnz .gb_collar_j1
    movss xmm7, [C_118]
    jmp .gb_collar_done
.gb_collar_j1:
    cmp r13d, 1
    jne .gb_collar_done
    movss xmm7, [C_106]
.gb_collar_done:
    movss xmm5, [C_0055]
    cmp eax, 3
    jl .gb_amp_ok
    movss xmm5, [C_0030]
.gb_amp_ok:
    movaps xmm6, xmm5
    mulss xmm6, [C_05]
    sub rsp, 16
    movss [rsp], xmm7
    movss [rsp+4], xmm5
    movss [rsp+8], xmm6
    ; term1 = amp * sin(2a + seed*2pi + s*2.2)
    movss xmm0, [rbp+GB_ANG]
    addss xmm0, xmm0
    movss xmm1, [rbp+GB_SEEDL]
    mulss xmm1, [C_2PI]
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_SW]
    mulss xmm1, [C_22]
    addss xmm0, xmm1
    call sinf
    mulss xmm0, [rsp+4]
    movss [rsp+12], xmm0
    ; term2 = 0.5amp * sin(3a - s*3.1 + 1.3)
    movss xmm0, [rbp+GB_ANG]
    mulss xmm0, [C_3]
    movss xmm1, [rbp+GB_SW]
    mulss xmm1, [C_31]
    subss xmm0, xmm1
    addss xmm0, [C_13]
    call sinf
    mulss xmm0, [rsp+8]
    addss xmm0, [rsp+12]
    addss xmm0, [C_1]
    mulss xmm0, [rsp]
    mulss xmm4, xmm0
    add rsp, 16
    jmp .gb_shape_done

.gb_shape_root:
    sub rsp, 16
    movss xmm0, [rbp+GB_ANG]
    mulss xmm0, [C_3]
    movss xmm1, [rbp+GB_SEEDL]
    mulss xmm1, [C_2PI]
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_SW]
    mulss xmm1, [C_4]
    addss xmm0, xmm1
    call sinf
    mulss xmm0, [C_008]
    movss [rsp], xmm0
    movss xmm0, [rbp+GB_ANG]
    mulss xmm0, [C_5]
    movss xmm1, [rbp+GB_SW]
    addss xmm0, xmm1
    addss xmm0, xmm1
    call sinf
    mulss xmm0, [C_004]
    addss xmm0, [rsp]
    addss xmm0, [C_1]
    mulss xmm4, xmm0
    add rsp, 16
.gb_shape_done:

    movss xmm0, [rbp+GB_T0]
    mulss xmm0, xmm4
    addss xmm0, [rbp+GB_POS]
    movss [TMPV+V_PX], xmm0
    movss xmm0, [rbp+GB_T0+4]
    mulss xmm0, xmm4
    addss xmm0, [rbp+GB_POS+4]
    movss [TMPV+V_PY], xmm0
    movss xmm0, [rbp+GB_T0+8]
    mulss xmm0, xmm4
    addss xmm0, [rbp+GB_POS+8]
    movss [TMPV+V_PZ], xmm0
    mov eax, [rbp+GB_T0]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+GB_T0+4]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+GB_T0+8]
    mov [TMPV+V_NZ], eax
    cvtsi2ss xmm0, ebx
    divss xmm0, [rbp+GB_SIDEF]
    movss [TMPV+V_U], xmm0
    movss xmm0, [rbp+GB_SW]
    movss [TMPV+V_V], xmm0
    mov eax, [rbp+GB_COLR]
    mov [TMPV+V_CR], eax
    mov eax, [rbp+GB_COLG]
    mov [TMPV+V_CG], eax
    mov eax, [rbp+GB_COLB]
    mov [TMPV+V_CB], eax
    mov eax, [rbp+GB_OLDA]
    mov [TMPV+V_A0], eax
    mov eax, [rbp+GB_MOSS]
    mov [TMPV+V_A1], eax
    mov eax, [rbp+GB_SEEDL]
    mov [TMPV+V_A2], eax
    mov dword [TMPV+V_A3], 0x3f400000       ; 0.75 shade
    call vtx_commit

    inc ebx
    jmp .gb_k_loop
.gb_k_done:

    ; connect previous ring to this ring
    test r13d, r13d
    jz .gb_no_connect
    xor ebx, ebx
.gb_idx_loop:
    cmp ebx, r14d
    jge .gb_no_connect
    mov eax, [rbp+GB_PREV]
    add eax, ebx                       ; a = prev + k
    lea ecx, [rax+1]                   ; b = prev + k + 1
    mov r8d, [rbp+GB_RING]
    add r8d, ebx                       ; c = ring + k
    lea r9d, [r8+1]                    ; d = ring + k + 1
    mov edi, eax
    mov esi, ecx
    mov edx, r8d
    call tri_commit                    ; (a, b, c)
    mov edi, ecx
    mov esi, r9d
    mov edx, r8d
    call tri_commit                    ; (b, d, c)
    inc ebx
    jmp .gb_idx_loop
.gb_no_connect:
    mov eax, [rbp+GB_RING]
    mov [rbp+GB_PREV], eax

    ; =========================================================================
    ;  POST-RING BEHAVIOUR
    ; =========================================================================
    mov eax, [rbp+GB_LEVEL]
    test eax, eax
    jz .gb_post_trunk
    cmp eax, 4
    jge .gb_post_twig_or_root

    ; ---- levels 1..3: spawn child branches ----------------------------------
    movss xmm0, [rbp+GB_TNOW]
    ucomiss xmm0, [rbp+GB_SPWN]
    jb .gb_post_leaves_low
    ucomiss xmm0, [rbp+GB_ENDT]
    ja .gb_post_leaves_low
    cmp dword [rbp+GB_SPCNT], 8
    jge .gb_post_leaves_low

    ; pitch = base + jitter
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_032]
    addss xmm0, [rbp+GB_SPITCH]
    movss [rbp+GB_OLDA], xmm0
    call sinf
    movss [rbp+GB_COLR], xmm0            ; temp sinP
    movss xmm0, [rbp+GB_OLDA]
    call cosf
    movss [rbp+GB_COLG], xmm0            ; temp cosP
    ; az = baseAz + count*golden + jitter
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_09]
    mov eax, [rbp+GB_SPCNT]
    cvtsi2ss xmm1, eax
    mulss xmm1, [C_GOLD]
    addss xmm0, xmm1
    addss xmm0, [rbp+GB_BASEAZ]
    movss [rbp+GB_OLDA], xmm0
    call sinf
    movss [rbp+GB_COLB], xmm0            ; sinA
    movss xmm0, [rbp+GB_OLDA]
    call cosf
    movss [rbp+GB_TMPI], xmm0            ; cosA (int slot holding float bits)

    ; T1 = dir*cosP + (U*cosA + V*sinA)*sinP
    movss xmm4, [rbp+GB_TMPI]            ; cosA
    movss xmm5, [rbp+GB_COLB]            ; sinA
    ; x
    movss xmm2, [rbp+GB_U]
    mulss xmm2, xmm4
    movss xmm3, [rbp+GB_V]
    mulss xmm3, xmm5
    addss xmm2, xmm3
    mulss xmm2, [rbp+GB_COLR]
    movss xmm3, [rbp+GB_DIR]
    mulss xmm3, [rbp+GB_COLG]
    addss xmm2, xmm3
    movss [rbp+GB_T1], xmm2
    ; y
    movss xmm2, [rbp+GB_U+4]
    mulss xmm2, xmm4
    movss xmm3, [rbp+GB_V+4]
    mulss xmm3, xmm5
    addss xmm2, xmm3
    mulss xmm2, [rbp+GB_COLR]
    movss xmm3, [rbp+GB_DIR+4]
    mulss xmm3, [rbp+GB_COLG]
    addss xmm2, xmm3
    movss [rbp+GB_T1+4], xmm2
    ; z
    movss xmm2, [rbp+GB_U+8]
    mulss xmm2, xmm4
    movss xmm3, [rbp+GB_V+8]
    mulss xmm3, xmm5
    addss xmm2, xmm3
    mulss xmm2, [rbp+GB_COLR]
    movss xmm3, [rbp+GB_DIR+8]
    mulss xmm3, [rbp+GB_COLG]
    addss xmm2, xmm3
    movss [rbp+GB_T1+8], xmm2
    lea rdi, [rbp+GB_T1]
    call vec_norm

    ; length = len * lenf * (1 - 0.27*t) * (0.82 + 0.36*rnd)
    movss xmm0, [rbp+GB_LENL]
    mulss xmm0, [rbp+GB_SLEN]
    movss xmm1, [C_1]
    movss xmm2, [rbp+GB_TNOW]
    mulss xmm2, [C_027]
    subss xmm1, xmm2
    mulss xmm0, xmm1
    movss [rbp+GB_OLDA], xmm0
    call rand01
    mulss xmm0, [C_036]
    addss xmm0, [C_82]
    mulss xmm0, [rbp+GB_OLDA]
    maxss xmm0, [C_28]
    movss [rbp+GB_CHILD+BP_LEN], xmm0
    ; radius = rad * (0.60 + 0.14*rnd)
    call rand01
    mulss xmm0, [C_014]
    addss xmm0, [C_60]
    mulss xmm0, [rbp+GB_RADW]
    maxss xmm0, [C_0006]
    movss [rbp+GB_CHILD+BP_R0], xmm0
    mulss xmm0, [C_026]
    maxss xmm0, [C_00022]
    movss [rbp+GB_CHILD+BP_R1], xmm0
    ; pos & dir
    mov eax, [rbp+GB_POS]
    mov [rbp+GB_CHILD+BP_X], eax
    mov eax, [rbp+GB_POS+4]
    mov [rbp+GB_CHILD+BP_Y], eax
    mov eax, [rbp+GB_POS+8]
    mov [rbp+GB_CHILD+BP_Z], eax
    mov eax, [rbp+GB_T1]
    mov [rbp+GB_CHILD+BP_DX], eax
    mov eax, [rbp+GB_T1+4]
    mov [rbp+GB_CHILD+BP_DY], eax
    mov eax, [rbp+GB_T1+8]
    mov [rbp+GB_CHILD+BP_DZ], eax
    ; child level tables
    mov eax, [rbp+GB_LEVEL]
    inc eax
    lea rdx, [LV_SIDES]
    mov ecx, [rdx+rax*4]
    mov [rbp+GB_CHILD+BP_SIDES], ecx
    lea rdx, [LV_BEND]
    movss xmm0, [rdx+rax*4]
    movss [rbp+GB_CHILD+BP_BEND], xmm0
    lea rdx, [LV_TROP]
    movss xmm0, [rdx+rax*4]
    movss [rbp+GB_CHILD+BP_TROP], xmm0
    mov [rbp+GB_CHILD+BP_LEVEL], eax
    call rand01
    movss [rbp+GB_CHILD+BP_AZ], xmm0
    call rand01
    movss [rbp+GB_CHILD+BP_SEED], xmm0
    mov dword [rbp+GB_CHILD+BP_FLAGS], 0
    ; schedule
    inc dword [rbp+GB_SPCNT]
    call rand01
    mulss xmm0, [C_056]
    addss xmm0, [C_072]
    mulss xmm0, [rbp+GB_SPSTEP]
    addss xmm0, [rbp+GB_SPWN]
    movss [rbp+GB_SPWN], xmm0
    lea rcx, [rbp+GB_CHILD]
    call grow_branch
    jmp .gb_post_fruit

.gb_post_leaves_low:
    ; ---- level 3: occasional leaves along the distal half --------------------
    cmp dword [rbp+GB_LEVEL], 3
    jne .gb_post_fruit
    test r13d, r13d
    jz .gb_post_fruit
    cmp r13d, r15d
    jge .gb_post_fruit
    movss xmm0, [rbp+GB_TNOW]
    ucomiss xmm0, [C_60]
    jb .gb_post_fruit
    call rand01
    ucomiss xmm0, [C_L3P]
    ja .gb_post_fruit
    mov eax, [rbp+GB_LEAFCNT]
    inc dword [rbp+GB_LEAFCNT]
    and eax, 1
    jz .gb_l3_neg
    movss xmm0, [C_SIDE_ANG]
    jmp .gb_l3_base
.gb_l3_neg:
    movss xmm0, [C_NSIDE_ANG]
.gb_l3_base:
    movss [rbp+GB_TMPF], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_11]
    addss xmm0, [rbp+GB_TMPF]
    xor r9d, r9d
    call .gb_side_leaf
    jmp .gb_post_fruit

.gb_post_twig_or_root:
    cmp eax, 4
    jne .gb_post_fruit
    ; ---- level 4 (twig): paired leaves at every ring except base & tip ------
    test r13d, r13d
    jz .gb_post_fruit
    cmp r13d, r15d
    jge .gb_post_fruit
    movss xmm0, [rbp+GB_TNOW]
    ucomiss xmm0, [C_015]
    jb .gb_post_fruit
    ucomiss xmm0, [C_096]
    ja .gb_post_fruit
    call rand01
    ucomiss xmm0, [C_DBL]
    jb .gb_tw_one
    mov dword [rbp+GB_TMPI], 2
    jmp .gb_tw_nb
.gb_tw_one:
    mov dword [rbp+GB_TMPI], 1
.gb_tw_nb:
    xor ebx, ebx
.gb_tw_loop:
    cmp ebx, [rbp+GB_TMPI]
    jge .gb_post_fruit
    mov eax, [rbp+GB_LEAFCNT]
    inc dword [rbp+GB_LEAFCNT]
    and eax, 1
    jz .gb_tw_neg
    movss xmm0, [C_SIDE_ANG]
    jmp .gb_tw_base
.gb_tw_neg:
    movss xmm0, [C_NSIDE_ANG]
.gb_tw_base:
    movss [rbp+GB_TMPF], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_11]
    addss xmm0, [rbp+GB_TMPF]
    movss [rbp+GB_TMPF], xmm0
    ; 12% young flush leaf
    xor r9d, r9d
    call rand01
    ucomiss xmm0, [C_YOUNG]
    ja .gb_tw_flags
    mov r9d, 1
.gb_tw_flags:
    movss xmm0, [rbp+GB_TMPF]
    call .gb_side_leaf
    inc ebx
    jmp .gb_tw_loop

.gb_post_fruit:
    ; ---- hanging fruit chance (levels 2..4) ----------------------------------
    mov eax, [rbp+GB_LEVEL]
    cmp eax, 2
    jl .gb_next_ring
    cmp eax, 4
    jg .gb_next_ring
    test r13d, r13d
    jz .gb_next_ring
    movss xmm0, [rbp+GB_FPROB]
    xorps xmm1, xmm1
    ucomiss xmm0, xmm1
    jbe .gb_next_ring
    movss xmm1, [rbp+GB_TNOW]
    ucomiss xmm1, [C_022]
    jb .gb_next_ring
    ucomiss xmm1, [C_096]
    ja .gb_next_ring
    cmp dword [FRUIT_CTR], FRUIT_CAP
    jge .gb_next_ring
    call rand01
    ucomiss xmm0, [rbp+GB_FPROB]
    ja .gb_next_ring
    lea rcx, [rbp+GB_POS]
    lea rdx, [rbp+GB_DIR]
    lea r8, [rbp+GB_U]
    lea r9, [rbp+GB_V]
    call place_fruit

.gb_next_ring:
    inc r13d
    jmp .gb_ring_loop

; =============================================================================
;  POST-TRUNK: scheduled scaffolds + central leader
; =============================================================================
.gb_post_trunk:
    xor ebx, ebx                       ; event i = 0..6
.gb_trunk_ev_loop:
    cmp ebx, 7
    jge .gb_next_ring
    mov eax, [rbp+GB_MASK]
    bt eax, ebx
    jc .gb_trunk_ev_next
    lea rdx, [TRUNK_T]
    movss xmm0, [rbp+GB_TNOW]
    ucomiss xmm0, [rdx+rbx*4]
    jb .gb_trunk_ev_next
    bts eax, ebx
    mov [rbp+GB_MASK], eax
    ; azimuth = TRUNK_AZ[i] + jitter
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_055]
    lea rdx, [TRUNK_AZ]
    addss xmm0, [rdx+rbx*4]
    movss [rbp+GB_OLDA], xmm0
    call sinf
    movss [rbp+GB_T0], xmm0            ; sinA
    movss xmm0, [rbp+GB_OLDA]
    call cosf
    movss [rbp+GB_T0+4], xmm0          ; cosA
    ; polar = TRUNK_POLAR[i] + jitter
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_012]
    lea rdx, [TRUNK_POLAR]
    addss xmm0, [rdx+rbx*4]
    movss [rbp+GB_OLDA], xmm0
    call sinf
    movss [rbp+GB_T0+8], xmm0          ; sinP
    movss xmm0, [rbp+GB_OLDA]
    call cosf
    movss [rbp+GB_T0+12], xmm0         ; cosP  (GB_T0+12 is free, T0 occupies 12.. only)
    ; dir = (sinP*cosA, cosP, sinP*sinA) -> GB_T2
    movss xmm0, [rbp+GB_T0+8]
    mulss xmm0, [rbp+GB_T0+4]
    movss [rbp+GB_T2], xmm0
    movss xmm0, [rbp+GB_T0+12]
    movss [rbp+GB_T2+4], xmm0
    movss xmm0, [rbp+GB_T0+8]
    mulss xmm0, [rbp+GB_T0]
    movss [rbp+GB_T2+8], xmm0
    lea rdi, [rbp+GB_T2]
    call vec_norm
    ; child params
    mov eax, [rbp+GB_POS]
    mov [rbp+GB_CHILD+BP_X], eax
    mov eax, [rbp+GB_POS+4]
    mov [rbp+GB_CHILD+BP_Y], eax
    mov eax, [rbp+GB_POS+8]
    mov [rbp+GB_CHILD+BP_Z], eax
    mov eax, [rbp+GB_T2]
    mov [rbp+GB_CHILD+BP_DX], eax
    mov eax, [rbp+GB_T2+4]
    mov [rbp+GB_CHILD+BP_DY], eax
    mov eax, [rbp+GB_T2+8]
    mov [rbp+GB_CHILD+BP_DZ], eax
    call rand01
    mulss xmm0, [C_016]
    addss xmm0, [C_92]
    lea rdx, [TRUNK_LEN]
    mulss xmm0, [rdx+rbx*4]
    movss [rbp+GB_CHILD+BP_LEN], xmm0
    lea rdx, [TRUNK_RFRAC]
    movss xmm0, [rdx+rbx*4]
    mulss xmm0, [rbp+GB_RADW]
    movss [rbp+GB_CHILD+BP_R0], xmm0
    mulss xmm0, [C_022]
    maxss xmm0, [C_006]
    movss [rbp+GB_CHILD+BP_R1], xmm0
    mov dword [rbp+GB_CHILD+BP_SIDES], 12
    mov dword [rbp+GB_CHILD+BP_BEND], 0x3e851eb8  ; 0.26
    lea rdx, [TRUNK_TROP]
    movss xmm0, [rdx+rbx*4]
    movss [rbp+GB_CHILD+BP_TROP], xmm0
    mov dword [rbp+GB_CHILD+BP_LEVEL], 1
    call rand01
    movss [rbp+GB_CHILD+BP_AZ], xmm0
    call rand01
    movss [rbp+GB_CHILD+BP_SEED], xmm0
    mov dword [rbp+GB_CHILD+BP_FLAGS], 0
    lea rcx, [rbp+GB_CHILD]
    call grow_branch
.gb_trunk_ev_next:
    inc ebx
    jmp .gb_trunk_ev_loop

; =============================================================================
;  END OF BRANCH: twig tip flush + blossom cluster
; =============================================================================
.gb_after_loop:
    cmp dword [rbp+GB_LEVEL], 4
    jne .gb_done
    ; 4 radiating tip leaves
    xor ebx, ebx
.gb_tip_loop:
    cmp ebx, 4
    jge .gb_tip_extra
    lea rdx, [QUAD_ANG]
    movss xmm0, [rdx+rbx*4]
    addss xmm0, [C_030]
    movss [rbp+GB_TMPF], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_07]
    addss xmm0, [rbp+GB_TMPF]
    ; vary flag: alternating young leaves
    xor r9d, r9d
    test ebx, 3
    jnz .gb_tip_flags
    mov r9d, 1
.gb_tip_flags:
    call .gb_side_leaf
    inc ebx
    jmp .gb_tip_loop
.gb_tip_extra:
    mov eax, [rbp+GB_LEAFCNT]
    and eax, 1
    jz .gb_tip_extra_neg
    movss xmm0, [C_SIDE_ANG]
    jmp .gb_tip_extra_go
.gb_tip_extra_neg:
    movss xmm0, [C_NSIDE_ANG]
.gb_tip_extra_go:
    addss xmm0, [C_020]
    mov r9d, 1
    call .gb_side_leaf
    ; chance of a blossom / bud cluster at the tip
    cmp dword [BLOS_CTR], 95
    jge .gb_done
    call rand01
    ucomiss xmm0, [C_0145]
    ja .gb_done
    lea rcx, [rbp+GB_POS]
    lea rdx, [rbp+GB_DIR]
    lea r8, [rbp+GB_U]
    lea r9, [rbp+GB_V]
    call blossom_cluster

.gb_done:
    add rsp, GB_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; -----------------------------------------------------------------------------
;  local helper .gb_side_leaf
;    in: xmm0 = azimuth around branch, r9d = leaf flags
;    uses grow_branch's rbp frame; preserves rbx, r12-r15
; -----------------------------------------------------------------------------
.gb_side_leaf:
    sub rsp, 64
    movss [rsp], xmm0
    mov [rsp+4], r9d
    call sinf
    movss [rsp+8], xmm0                  ; sinA
    movss xmm0, [rsp]
    call cosf
    movss [rsp+12], xmm0                 ; cosA
    ; radial -> GB_T0
    movss xmm0, [rsp+12]
    movss xmm1, [rsp+8]
    movss xmm2, [rbp+GB_U]
    mulss xmm2, xmm0
    movss xmm3, [rbp+GB_V]
    mulss xmm3, xmm1
    addss xmm2, xmm3
    movss [rbp+GB_T0], xmm2
    movss xmm2, [rbp+GB_U+4]
    mulss xmm2, xmm0
    movss xmm3, [rbp+GB_V+4]
    mulss xmm3, xmm1
    addss xmm2, xmm3
    movss [rbp+GB_T0+4], xmm2
    movss xmm2, [rbp+GB_U+8]
    mulss xmm2, xmm0
    movss xmm3, [rbp+GB_V+8]
    mulss xmm3, xmm1
    addss xmm2, xmm3
    movss [rbp+GB_T0+8], xmm2
    ; origin -> GB_T2 = pos + radial*(rad*0.85 + 0.004)
    movss xmm0, [rbp+GB_RADW]
    mulss xmm0, [C_85]
    addss xmm0, [C_004]
    movss xmm1, [rbp+GB_T0]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_POS]
    movss [rbp+GB_T2], xmm1
    movss xmm1, [rbp+GB_T0+4]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_POS+4]
    movss [rbp+GB_T2+4], xmm1
    movss xmm1, [rbp+GB_T0+8]
    mulss xmm1, xmm0
    addss xmm1, [rbp+GB_POS+8]
    movss [rbp+GB_T2+8], xmm1
    ; random direction coefficients
    call rand01
    mulss xmm0, [C_042]
    addss xmm0, [C_028]
    movss [rsp+16], xmm0                 ; fDir
    call rand01
    mulss xmm0, [C_032]
    addss xmm0, [C_012]
    movss [rsp+20], xmm0                 ; fUp
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_07]
    movss [rsp+24], xmm0                 ; jU
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_07]
    movss [rsp+28], xmm0                 ; jV
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_05]
    movss [rsp+32], xmm0                 ; jD
    ; F -> GB_T1
    movss xmm4, [rsp+16]
    addss xmm4, [rsp+32]                 ; dir weight
    movss xmm5, [rsp+24]                 ; jU
    movss xmm6, [rsp+28]                 ; jV
    ; x
    movss xmm0, [rbp+GB_T0]
    mulss xmm0, [C_90]
    movss xmm1, [rbp+GB_DIR]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_U]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_V]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss [rbp+GB_T1], xmm0
    ; y (+ fUp)
    movss xmm0, [rbp+GB_T0+4]
    mulss xmm0, [C_90]
    movss xmm1, [rbp+GB_DIR+4]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_U+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_V+4]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    addss xmm0, [rsp+20]
    movss [rbp+GB_T1+4], xmm0
    ; z
    movss xmm0, [rbp+GB_T0+8]
    mulss xmm0, [C_90]
    movss xmm1, [rbp+GB_DIR+8]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_U+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_V+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss [rbp+GB_T1+8], xmm0
    lea rdi, [rbp+GB_T1]
    call vec_norm
    ; N0 -> GB_T0 = radial*0.55 + up*0.90 + random lateral
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_05]
    movss [rsp+36], xmm0                 ; nU
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_05]
    movss [rsp+40], xmm0                 ; nV
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_03]
    movss [rsp+44], xmm0                 ; nD
    movss xmm5, [rsp+36]
    movss xmm6, [rsp+40]
    movss xmm7, [rsp+44]
    movss xmm0, [rbp+GB_T0]
    mulss xmm0, [C_055]
    movss xmm1, [rbp+GB_U]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_V]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_DIR]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    movss [rbp+GB_T0], xmm0
    movss xmm0, [rbp+GB_T0+4]
    mulss xmm0, [C_055]
    addss xmm0, [C_90]
    movss xmm1, [rbp+GB_U+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_V+4]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_DIR+4]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    movss [rbp+GB_T0+4], xmm0
    movss xmm0, [rbp+GB_T0+8]
    mulss xmm0, [C_055]
    movss xmm1, [rbp+GB_U+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_V+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss xmm1, [rbp+GB_DIR+8]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    movss [rbp+GB_T0+8], xmm0
    ; make_leaf(origin=GB_T2, F=GB_T1, N0=GB_T0, flags)
    mov r9d, [rsp+4]
    lea rcx, [rbp+GB_T2]
    lea rdx, [rbp+GB_T1]
    lea r8, [rbp+GB_T0]
    call make_leaf
    add rsp, 64
    ret

; -----------------------------------------------------------------------------
;  growth constants
; -----------------------------------------------------------------------------
section .rodata
align 16
C_120       dd 1.2
C_038       dd 0.38
C_075       dd 0.75
C_015       dd 0.15
C_016       dd 0.16
C_92        dd 0.92
C_85        dd 0.85
C_070       dd 0.70
C_125       dd 1.25
C_078       dd 0.78
C_5         dd 5.0
C_07        dd 0.7
C_8         dd 8.0
C_12        dd 1.2
C_045       dd 0.45
C_011       dd 0.11
C_23        dd 2.3
C_04        dd 0.4
C_7         dd 7.0
C_26        dd 2.6
C_005       dd 0.05
C_003       dd 0.03
C_0055      dd 0.055
C_0030      dd 0.030
C_05        dd 0.5
C_118       dd 1.18
C_106       dd 1.06
C_22        dd 2.2
C_31        dd 3.1
C_13        dd 1.3
C_008       dd 0.08
C_004       dd 0.04
C_088       dd 0.88
C_4         dd 4.0
C_032       dd 0.32
C_09        dd 0.9
C_82        dd 0.82
C_36        dd 0.36
C_027       dd 0.27
C_28        dd 0.28
C_60        dd 0.60
C_14        dd 0.14
C_0006      dd 0.006
C_026       dd 0.26
C_00022     dd 0.0022
C_056       dd 0.56
C_072       dd 0.72
C_096       dd 0.96
C_022       dd 0.22
C_055       dd 0.55
C_030       dd 0.30
C_020       dd 0.2
C_0145      dd 0.145
C_48        dd 0.48
C_90        dd 0.90
C_NSIDE_ANG dd -1.25
C_SIDE_ANG  dd 1.25
C_FRAC1     dd 0.135
C_11        dd 1.1
C_006       dd 0.006
C_YOUNG     dd 0.055
C_DBL       dd 0.55
C_L3P       dd 0.62
C_036       dd 0.36
C_014       dd 0.14
C_45        dd 0.45
C_012       dd 0.12
C_042       dd 0.42
C_028       dd 0.28
C_03        dd 0.30
QUAD_ANG    dd 0.0, 1.5707963, 3.1415927, 4.7123890
section .text

; =============================================================================
;  Trunk and roots
; =============================================================================
grow_trunk:
    push rbp
    mov rbp, rsp
    sub rsp, 152
    lea rcx, [rbp-128]
    mov dword [rcx+BP_X], 0x3ca3d70a      ; 0.02
    mov dword [rcx+BP_Y], 0xbe6147ae      ; -0.22
    mov dword [rcx+BP_Z], 0x00000000
    mov dword [rcx+BP_DX], 0x3d75c28f      ; 0.06
    mov dword [rcx+BP_DY], 0x3f800000      ; 1.0
    mov dword [rcx+BP_DZ], 0x3d0f5c29      ; 0.035
    push rcx
    lea rdi, [rcx+BP_DX]
    call vec_norm
    pop rcx
    mov eax, [C_TRUNK_LEN]
    mov [rcx+BP_LEN], eax
    mov eax, [C_TRUNK_R0]
    mov [rcx+BP_R0], eax
    mov eax, [C_TRUNK_R1]
    mov [rcx+BP_R1], eax
    mov dword [rcx+BP_SIDES], 22
    mov dword [rcx+BP_BEND], 0x3e6147ae    ; 0.22
    mov dword [rcx+BP_TROP], 0x00000000
    mov dword [rcx+BP_LEVEL], 0
    mov dword [rcx+BP_AZ], 0
    mov dword [rcx+BP_SEED], 0x3e99999a     ; 0.3
    mov dword [rcx+BP_FLAGS], 0
    call grow_branch
    leave
    ret

grow_roots:
    push rbp
    mov rbp, rsp
    push rbx
    sub rsp, 152
    xor ebx, ebx                        ; i = 0..4
.gr_loop:
    cmp ebx, 5
    jge .gr_small
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [C_04]
    cvtsi2ss xmm1, ebx
    mulss xmm1, [C_2PI]
    divss xmm1, [C_5]
    addss xmm0, xmm1
    addss xmm0, [GR_35]
    movss [rsp+8], xmm0                 ; az
    call sinf
    movss [rsp+12], xmm0                ; sin
    movss xmm0, [rsp+8]
    call cosf
    movss [rsp+16], xmm0                ; cos
    ; start pos
    movss xmm0, [rsp+16]
    mulss xmm0, [GR_17]
    addss xmm0, [GR_002]
    movss [rbp-128+BP_X], xmm0
    mov dword [rbp-128+BP_Y], 0x3df0a3d7  ; 0.1175
    movss xmm0, [rsp+12]
    mulss xmm0, [GR_17]
    movss [rbp-128+BP_Z], xmm0
    ; dir = normalize(cos*0.95, -0.23, sin*0.95)
    movss xmm0, [rsp+16]
    mulss xmm0, [GR_95]
    movss [rbp-128+BP_DX], xmm0
    mov dword [rbp-128+BP_DY], 0xbe6b851f  ; -0.23
    movss xmm0, [rsp+12]
    mulss xmm0, [GR_95]
    movss [rbp-128+BP_DZ], xmm0
    lea rdi, [rbp-128+BP_DX]
    call vec_norm
    ; len, radius
    call rand01
    mulss xmm0, [GR_45]
    addss xmm0, [GR_95]
    movss [rbp-128+BP_LEN], xmm0
    call rand01
    mulss xmm0, [GR_018]
    addss xmm0, [GR_75]
    movss [rbp-128+BP_R0], xmm0
    mov dword [rbp-128+BP_R1], 0x3c75c28f  ; 0.015
    mov dword [rbp-128+BP_SIDES], 8
    mov dword [rbp-128+BP_BEND], 0x3f000000 ; 0.5
    mov dword [rbp-128+BP_TROP], 0xbe8f5c29 ; -0.28
    mov dword [rbp-128+BP_LEVEL], 5
    mov dword [rbp-128+BP_AZ], 0
    call rand01
    movss [rbp-128+BP_SEED], xmm0
    mov dword [rbp-128+BP_FLAGS], 0
    lea rcx, [rbp-128]
    call grow_branch
    inc ebx
    jmp .gr_loop
.gr_small:
    xor ebx, ebx
.grs_loop:
    cmp ebx, 4
    jge .gr_done
    call rand01
    mulss xmm0, [C_2PI]
    cvtsi2ss xmm1, ebx
    mulss xmm1, [C_HALFPI]
    addss xmm0, xmm1
    movss [rsp+8], xmm0
    call sinf
    movss [rsp+12], xmm0
    movss xmm0, [rsp+8]
    call cosf
    movss [rsp+16], xmm0
    movss xmm0, [rsp+16]
    mulss xmm0, [GR_27]
    addss xmm0, [GR_002]
    movss [rbp-128+BP_X], xmm0
    mov dword [rbp-128+BP_Y], 0x3d4ccccd  ; 0.05
    movss xmm0, [rsp+12]
    mulss xmm0, [GR_27]
    movss [rbp-128+BP_Z], xmm0
    movss xmm0, [rsp+16]
    mulss xmm0, [GR_98]
    movss [rbp-128+BP_DX], xmm0
    mov dword [rbp-128+BP_DY], 0xbe99999a  ; -0.30
    movss xmm0, [rsp+12]
    mulss xmm0, [GR_98]
    movss [rbp-128+BP_DZ], xmm0
    lea rdi, [rbp-128+BP_DX]
    call vec_norm
    call rand01
    mulss xmm0, [GR_025]
    addss xmm0, [GR_35]
    movss [rbp-128+BP_LEN], xmm0
    mov dword [rbp-128+BP_R0], 0x3d23d70a  ; 0.04
    mov dword [rbp-128+BP_R1], 0x3c23d70a  ; 0.01
    mov dword [rbp-128+BP_SIDES], 6
    mov dword [rbp-128+BP_BEND], 0x3f000000
    mov dword [rbp-128+BP_TROP], 0xbe99999a ; -0.30
    mov dword [rbp-128+BP_LEVEL], 5
    mov dword [rbp-128+BP_AZ], 0
    call rand01
    movss [rbp-128+BP_SEED], xmm0
    mov dword [rbp-128+BP_FLAGS], 0
    lea rcx, [rbp-128]
    call grow_branch
    inc ebx
    jmp .grs_loop
.gr_done:
    add rsp, 152
    pop rbx
    pop rbp
    ret

section .rodata
GR_35 dd 0.35
GR_17 dd 0.17
GR_002 dd 0.02
GR_95 dd 0.95
GR_45 dd 0.45
GR_018 dd 0.018
GR_075 dd 0.075
GR_27 dd 0.27
GR_98 dd 0.98
GR_75 dd 0.075
GR_025 dd 0.25
section .text


; =============================================================================
;  SECTION 4 ? Leaf & petal blade geometry
; =============================================================================
%define LF_O      -56
%define LF_F      -72
%define LF_Y      -88
%define LF_X      -104
%define LF_T0     -120
%define LF_T1     -136
%define LF_T2     -152
%define LF_GRID   -756
%define LF_BASE   -760
%define LF_U      -764
%define LF_HW     -768
%define LF_CT     -772
%define LF_ST     -776
%define LF_LIFT   -780
%define LF_LEN    -784
%define LF_WID    -788
%define LF_KIND   -792
%define LF_WAVE   -796
%define LF_FRAME  760

; -----------------------------------------------------------------------------
;  emit_leaf_geom(rcx=origin, rdx=F, r8=N0)
;  Emits a 10-row x 5-column curved blade (50 verts, 72 tris) into the
;  currently selected buffer. LP_KIND 0 = citrus leaf, 1 = rounded petal.
; -----------------------------------------------------------------------------
emit_leaf_geom:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, LF_FRAME
    ; origin & forward axis
    mov eax, [rcx]
    mov [rbp+LF_O], eax
    mov eax, [rcx+4]
    mov [rbp+LF_O+4], eax
    mov eax, [rcx+8]
    mov [rbp+LF_O+8], eax
    mov eax, [rdx]
    mov [rbp+LF_F], eax
    mov eax, [rdx+4]
    mov [rbp+LF_F+4], eax
    mov eax, [rdx+8]
    mov [rbp+LF_F+8], eax
    lea rdi, [rbp+LF_F]
    call vec_norm
    ; Y = normalize(N0 - F*(N0.F))
    mov eax, [r8]
    mov [rbp+LF_Y], eax
    mov eax, [r8+4]
    mov [rbp+LF_Y+4], eax
    mov eax, [r8+8]
    mov [rbp+LF_Y+8], eax
    lea rdi, [rbp+LF_Y]
    lea rsi, [rbp+LF_F]
    call vec_dot
    movaps xmm3, xmm0
    movss xmm0, [rbp+LF_F]
    mulss xmm0, xmm3
    movss xmm1, [rbp+LF_Y]
    subss xmm1, xmm0
    movss [rbp+LF_Y], xmm1
    movss xmm0, [rbp+LF_F+4]
    mulss xmm0, xmm3
    movss xmm1, [rbp+LF_Y+4]
    subss xmm1, xmm0
    movss [rbp+LF_Y+4], xmm1
    movss xmm0, [rbp+LF_F+8]
    mulss xmm0, xmm3
    movss xmm1, [rbp+LF_Y+8]
    subss xmm1, xmm0
    movss [rbp+LF_Y+8], xmm1
    lea rdi, [rbp+LF_Y]
    call vec_norm
    ; X = Y x F
    lea rdi, [rbp+LF_X]
    lea rsi, [rbp+LF_Y]
    lea rdx, [rbp+LF_F]
    call vec_cross
    mov rax, [CUR]
    mov eax, [rax+BD_VCNT]
    mov [rbp+LF_BASE], eax
    mov eax, [LEAFP+LP_LEN]
    mov [rbp+LF_LEN], eax
    mov eax, [LEAFP+LP_WID]
    mov [rbp+LF_WID], eax
    mov eax, [LEAFP+LP_KIND]
    mov [rbp+LF_KIND], eax

    ; =========================================================================
    ;  build the 10 x 5 world-space grid
    ; =========================================================================
    xor r12d, r12d
.lf_row_loop:
    cmp r12d, 10
    jge .lf_rows_done
    lea rdx, [LEAF_ROWS]
    movss xmm0, [rdx+r12*4]
    movss [rbp+LF_U], xmm0
    mov eax, [rbp+LF_KIND]
    test eax, eax
    jnz .lf_prof_petal
    ; citrus leaf: widest at u = 0.42, cuneate base, acute drip-tip
    ucomiss xmm0, [K4_042]
    jae .lf_prof_leaf_tip
    divss xmm0, [K4_042]
    movss xmm1, [K4_118]
    call powf
    mulss xmm0, [C_HALFPI]
    call sinf
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss xmm1, [K4_085]
    call powf
    jmp .lf_prof_apply
.lf_prof_leaf_tip:
    subss xmm0, [K4_042]
    divss xmm0, [K4_58]
    minss xmm0, [C_1]
    movss xmm1, [K4_092]
    call powf
    mulss xmm0, [C_HALFPI]
    call cosf
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss xmm1, [K4_076]
    call powf
    jmp .lf_prof_apply
.lf_prof_petal:
    ; broad rounded petal
    movss xmm1, [K4_104]
    call powf
    mulss xmm0, [C_PI]
    call sinf
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    movss xmm1, [K4_050]
    call powf
.lf_prof_apply:
    mulss xmm0, [rbp+LF_WID]
    mulss xmm0, [C_HALF]
    movss [rbp+LF_HW], xmm0
    ; midrib lift = -droop * len * u^2
    movss xmm0, [rbp+LF_U]
    movss xmm1, xmm0
    mulss xmm1, xmm1
    mulss xmm1, [LEAFP+LP_DROOP]
    mulss xmm1, [rbp+LF_LEN]
    xorps xmm2, xmm2
    subss xmm2, xmm1
    movss [rbp+LF_LIFT], xmm2
    ; twist
    mulss xmm0, [LEAFP+LP_TWIST]
    movss [rbp+LF_T0], xmm0
    call sinf
    movss [rbp+LF_ST], xmm0
    movss xmm0, [rbp+LF_T0]
    call cosf
    movss [rbp+LF_CT], xmm0
    ; margin wave amplitude
    movss xmm0, [rbp+LF_U]
    mulss xmm0, [K4_9]
    movss xmm1, [LEAFP+LP_A0]
    addss xmm0, xmm1
    call sinf
    mulss xmm0, [LEAFP+LP_WAVE]
    movss [rbp+LF_WAVE], xmm0

    xor r13d, r13d
.lf_col_loop:
    cmp r13d, 5
    jge .lf_col_done
    lea rdx, [LEAF_COLS]
    movss xmm7, [rdx+r13*4]             ; v in [-1, 1]
    mulss xmm7, [rbp+LF_HW]             ; x0 = v * halfw
    movss [rbp+LF_T0], xmm7
    ; yrel = (fold*ef1 - arch*ef2)*halfw + wave*v^2
    lea rdx, [LEAF_EF1]
    movss xmm1, [rdx+r13*4]             ; ef1
    lea rdx, [LEAF_EF2]
    movss xmm2, [rdx+r13*4]             ; ef2
    movss xmm0, [LEAFP+LP_FOLD]
    mulss xmm0, xmm1
    movss xmm3, [LEAFP+LP_ARCH]
    mulss xmm3, xmm2
    subss xmm0, xmm3
    mulss xmm0, [rbp+LF_HW]
    lea rdx, [LEAF_V2]
    movss xmm1, [rdx+r13*4]
    movss xmm2, [rbp+LF_WAVE]
    mulss xmm2, xmm1
    addss xmm0, xmm2
    movss [rbp+LF_T1], xmm0             ; yrel
    ; rotate cross-section by twist
    movss xmm1, [rbp+LF_T1]
    movss xmm2, xmm1
    mulss xmm1, [rbp+LF_CT]
    mulss xmm2, [rbp+LF_ST]
    movss xmm0, [rbp+LF_T0]
    mulss xmm0, [rbp+LF_CT]
    subss xmm0, xmm2                    ; xw
    movss [rbp+LF_T0], xmm0
    movss xmm0, [rbp+LF_T0]
    ; recompute x0*sin: x0 = v*halfw before twist
    lea rdx, [LEAF_COLS]
    movss xmm2, [rdx+r13*4]
    mulss xmm2, [rbp+LF_HW]
    mulss xmm2, [rbp+LF_ST]
    addss xmm1, xmm2
    addss xmm1, [rbp+LF_LIFT]
    movss [rbp+LF_T1], xmm1             ; yw
    movss xmm0, [rbp+LF_U]
    mulss xmm0, [rbp+LF_LEN]
    movss [rbp+LF_T2], xmm0             ; zw
    ; world position -> grid[(row*5+col)*12]
    imul eax, r12d, 5
    add eax, r13d
    imul eax, eax, 12
    lea r14, [rbp+LF_GRID]
    add r14, rax
    movss xmm0, [rbp+LF_X]
    mulss xmm0, [rbp+LF_T0]
    movss xmm1, [rbp+LF_Y]
    mulss xmm1, [rbp+LF_T1]
    addss xmm0, xmm1
    movss xmm1, [rbp+LF_F]
    mulss xmm1, [rbp+LF_T2]
    addss xmm0, xmm1
    addss xmm0, [rbp+LF_O]
    movss [r14], xmm0
    movss xmm0, [rbp+LF_X+4]
    mulss xmm0, [rbp+LF_T0]
    movss xmm1, [rbp+LF_Y+4]
    mulss xmm1, [rbp+LF_T1]
    addss xmm0, xmm1
    movss xmm1, [rbp+LF_F+4]
    mulss xmm1, [rbp+LF_T2]
    addss xmm0, xmm1
    addss xmm0, [rbp+LF_O+4]
    movss [r14+4], xmm0
    movss xmm0, [rbp+LF_X+8]
    mulss xmm0, [rbp+LF_T0]
    movss xmm1, [rbp+LF_Y+8]
    mulss xmm1, [rbp+LF_T1]
    addss xmm0, xmm1
    movss xmm1, [rbp+LF_F+8]
    mulss xmm1, [rbp+LF_T2]
    addss xmm0, xmm1
    addss xmm0, [rbp+LF_O+8]
    movss [r14+8], xmm0
    inc r13d
    jmp .lf_col_loop
.lf_col_done:
    inc r12d
    jmp .lf_row_loop
.lf_rows_done:

    ; =========================================================================
    ;  emit 50 vertices with finite-difference normals
    ; =========================================================================
    xor r12d, r12d
.lf_vrow:
    cmp r12d, 10
    jge .lf_vdone
    xor r13d, r13d
.lf_vcol:
    cmp r13d, 5
    jge .lf_vcol_done
    imul eax, r12d, 5
    add eax, r13d
    imul eax, eax, 12
    lea r14, [rbp+LF_GRID]
    add r14, rax
    ; along: next row - cur, or cur - prev on last row
    cmp r12d, 9
    jge .lf_along_last
    lea rsi, [r14+60]
    mov rdx, r14
    jmp .lf_along_go
.lf_along_last:
    mov rsi, r14
    lea rdx, [r14-60]
.lf_along_go:
    movss xmm0, [rsi]
    subss xmm0, [rdx]
    movss [rbp+LF_T0], xmm0
    movss xmm0, [rsi+4]
    subss xmm0, [rdx+4]
    movss [rbp+LF_T0+4], xmm0
    movss xmm0, [rsi+8]
    subss xmm0, [rdx+8]
    movss [rbp+LF_T0+8], xmm0
    ; across: +col - -col, or one-sided at the margins
    cmp r13d, 0
    je .lf_ac_left
    cmp r13d, 4
    je .lf_ac_right
    lea rsi, [r14+12]
    lea rdx, [r14-12]
    jmp .lf_ac_go
.lf_ac_left:
    lea rsi, [r14+12]
    mov rdx, r14
    jmp .lf_ac_go
.lf_ac_right:
    mov rsi, r14
    lea rdx, [r14-12]
.lf_ac_go:
    movss xmm0, [rsi]
    subss xmm0, [rdx]
    movss [rbp+LF_T1], xmm0
    movss xmm0, [rsi+4]
    subss xmm0, [rdx+4]
    movss [rbp+LF_T1+4], xmm0
    movss xmm0, [rsi+8]
    subss xmm0, [rdx+8]
    movss [rbp+LF_T1+8], xmm0
    lea rdi, [rbp+LF_T2]
    lea rsi, [rbp+LF_T0]
    lea rdx, [rbp+LF_T1]
    call vec_cross
    lea rdi, [rbp+LF_T2]
    call vec_norm
    mov eax, [r14]
    mov [TMPV+V_PX], eax
    mov eax, [r14+4]
    mov [TMPV+V_PY], eax
    mov eax, [r14+8]
    mov [TMPV+V_PZ], eax
    mov eax, [rbp+LF_T2]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+LF_T2+4]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+LF_T2+8]
    mov [TMPV+V_NZ], eax
    cvtsi2ss xmm0, r13d
    mulss xmm0, [K4_025]
    movss [TMPV+V_U], xmm0
    lea rdx, [LEAF_ROWS]
    movss xmm4, [rdx+r12*4]
    movss [TMPV+V_V], xmm4
    movss xmm5, [C_1]
    subss xmm5, xmm4
    movss xmm0, [LEAFP+LP_CR]
    mulss xmm0, xmm5
    movss xmm1, [LEAFP+LP_TR]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CR], xmm0
    movss xmm0, [LEAFP+LP_CG]
    mulss xmm0, xmm5
    movss xmm1, [LEAFP+LP_TG]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CG], xmm0
    movss xmm0, [LEAFP+LP_CB]
    mulss xmm0, xmm5
    movss xmm1, [LEAFP+LP_TB]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CB], xmm0
    mov eax, [LEAFP+LP_A0]
    mov [TMPV+V_A0], eax
    mov eax, [LEAFP+LP_A1]
    mov [TMPV+V_A1], eax
    mov eax, [LEAFP+LP_A2]
    mov [TMPV+V_A2], eax
    mov eax, [LEAFP+LP_A3]
    mov [TMPV+V_A3], eax
    call vtx_commit
    inc r13d
    jmp .lf_vcol
.lf_vcol_done:
    inc r12d
    jmp .lf_vrow
.lf_vdone:

    ; =========================================================================
    ;  triangles: 9 bands x 4 columns x 2
    ; =========================================================================
    xor r12d, r12d
.lf_irow:
    cmp r12d, 9
    jge .lf_idone
    xor r13d, r13d
.lf_icol:
    cmp r13d, 4
    jge .lf_icol_done
    imul eax, r12d, 5
    add eax, r13d
    add eax, [rbp+LF_BASE]              ; a
    lea ecx, [rax+1]                    ; b
    lea r8d, [rax+5]                    ; c2 (next row, same col)
    lea r9d, [r8+1]                     ; d
    mov edi, eax
    mov esi, r8d
    mov edx, ecx
    call tri_commit                     ; (a, c2, b)
    mov edi, ecx
    mov esi, r8d
    mov edx, r9d
    call tri_commit                     ; (b, c2, d)
    inc r13d
    jmp .lf_icol
.lf_icol_done:
    inc r12d
    jmp .lf_irow
.lf_idone:
    add rsp, LF_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; -----------------------------------------------------------------------------
;  emit_leaf_on buffer wrappers (temporarily select a descriptor, restore CUR)
; -----------------------------------------------------------------------------
emit_leaf_LEAF:
    push rbx
    mov rbx, [CUR]
    mov edi, B_LEAF
    call select_desc
    call emit_leaf_geom
    mov [CUR], rbx
    pop rbx
    ret

emit_leaf_CALX:
    push rbx
    mov rbx, [CUR]
    mov edi, B_CALX
    call select_desc
    call emit_leaf_geom
    mov [CUR], rbx
    pop rbx
    ret

emit_leaf_BLOS:
    push rbx
    mov rbx, [CUR]
    mov edi, B_BLOS
    call select_desc
    call emit_leaf_geom
    mov [CUR], rbx
    pop rbx
    ret

; -----------------------------------------------------------------------------
;  make_leaf(rcx=origin, rdx=F, r8=N0, r9d=flags)
;    flags: 0 mature hanging leaf, 1 young flush leaf, 2 fallen leaf
;    Fills LEAFP with randomised size, curl, twist & colour, then emits it.
; -----------------------------------------------------------------------------
make_leaf:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    sub rsp, 64
    mov rbx, rcx
    mov r12, rdx
    mov r13, r8
    mov r14d, r9d
    mov dword [LEAFP+LP_KIND], 0
    movss xmm0, [C_0]
    movss [LEAFP+LP_FLAG], xmm0

    ; ---- length ----
    call rand01
    cmp r14d, 2
    je .ml_len_fallen
    cmp r14d, 1
    je .ml_len_young
    mulss xmm0, [K4_MLR]
    addss xmm0, [K4_ML0]
    jmp .ml_len_set
.ml_len_young:
    mulss xmm0, [K4_YLR]
    addss xmm0, [K4_YL0]
    jmp .ml_len_set
.ml_len_fallen:
    mulss xmm0, [K4_0035]
    addss xmm0, [K4_0085]
.ml_len_set:
    movss [LEAFP+LP_LEN], xmm0
    movaps xmm5, xmm0
    ; width factor
    call rand01
    cmp r14d, 1
    je .ml_w_young
    mulss xmm0, [K4_MWR]
    addss xmm0, [K4_MW0]
    jmp .ml_w_set
.ml_w_young:
    mulss xmm0, [K4_YWR]
    addss xmm0, [K4_YW0]
    jmp .ml_w_set
    ; helper label to share width setter
.ml_w_young_done:
.ml_w_set:
    mulss xmm0, xmm5
    movss [LEAFP+LP_WID], xmm0

    ; ---- curvature ----
    call rand01
    cmp r14d, 2
    je .ml_dr_fallen
    cmp r14d, 1
    je .ml_dr_young
    mulss xmm0, [K4_022]
    addss xmm0, [K4_012]
    jmp .ml_dr_set
.ml_dr_young:
    mulss xmm0, [K4_014]
    addss xmm0, [K4_006]
    jmp .ml_dr_set
.ml_dr_fallen:
    mulss xmm0, [K4_022]
    subss xmm0, [K4_008]
.ml_dr_set:
    movss [LEAFP+LP_DROOP], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K4_TW]
    movss [LEAFP+LP_TWIST], xmm0
    call rand01
    mulss xmm0, [K4_FLR]
    addss xmm0, [K4_FL0]
    movss [LEAFP+LP_FOLD], xmm0
    call rand01
    mulss xmm0, [K4_ARR]
    addss xmm0, [K4_AR0]
    cmp r14d, 2
    jne .ml_arch_ok
    addss xmm0, [K4_012]
.ml_arch_ok:
    movss [LEAFP+LP_ARCH], xmm0
    call rand01
    mulss xmm0, [K4_WR]
    addss xmm0, [K4_W0]
    movss [LEAFP+LP_WAVE], xmm0

    ; ---- colour ----
    call rand01
    cmp r14d, 2
    je .ml_col_fallen
    cmp r14d, 1
    je .ml_col_young
    ; mature deep green with natural variation
    movaps xmm5, xmm0
    mulss xmm0, [K4_MCR]
    addss xmm0, [K4_MC0]
    movss [LEAFP+LP_CR], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K4_MCGR]
    addss xmm0, [K4_MCG0]
    movss [LEAFP+LP_CG], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K4_MCBR]
    addss xmm0, [K4_MCB0]
    movss [LEAFP+LP_CB], xmm0
    mov dword [LEAFP+LP_A1], 0x3f800000    ; age = 1
    mov dword [LEAFP+LP_A3], 0x3f800000    ; flex = 1
    jmp .ml_col_done
.ml_col_young:
    movaps xmm5, xmm0
    mulss xmm0, [K4_YCR]
    addss xmm0, [K4_YC0]
    movss [LEAFP+LP_CR], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K4_YCGR]
    addss xmm0, [K4_YCG0]
    movss [LEAFP+LP_CG], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K4_YCBR]
    addss xmm0, [K4_YCB0]
    movss [LEAFP+LP_CB], xmm0
    mov dword [LEAFP+LP_A1], 0x00000000    ; age = 0 (fresh flush)
    mov dword [LEAFP+LP_A3], 0x3f4ccccd    ; flex = 0.8
    jmp .ml_col_done
.ml_col_fallen:
    movaps xmm5, xmm0
    mulss xmm0, [K4_022]
    addss xmm0, [C_038]
    movss [LEAFP+LP_CR], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K4_011]
    addss xmm0, [K4_023]
    movss [LEAFP+LP_CG], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K4_003]
    addss xmm0, [K4_004]
    movss [LEAFP+LP_CB], xmm0
    mov dword [LEAFP+LP_A1], 0x3f000000    ; age 0.5 (dry)
    mov dword [LEAFP+LP_A3], 0            ; no wind flutter
.ml_col_done:
    mov eax, [LEAFP+LP_CR]
    mov [LEAFP+LP_TR], eax
    mov eax, [LEAFP+LP_CG]
    mov [LEAFP+LP_TG], eax
    mov eax, [LEAFP+LP_CB]
    mov [LEAFP+LP_TB], eax

    ; ---- aux: wind phase, age, shade, flex ----
    call rand01
    mulss xmm0, [C_2PI]
    movss [LEAFP+LP_A0], xmm0
    ; shade from crown depth
    cmp r14d, 2
    je .ml_shade_fallen
    mov rdi, rbx
    call canopy_q
    xorps xmm1, xmm1
    maxss xmm0, xmm1
    minss xmm0, [C_1]
    mulss xmm0, [K4_058]
    addss xmm0, [K4_SB0]
    movss [rbp-44], xmm0               ; temp shade
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K4_012]
    addss xmm0, [rbp-44]
    maxss xmm0, [K4_020]
    minss xmm0, [C_1]
    movss [LEAFP+LP_A2], xmm0
    jmp .ml_aux_done
.ml_shade_fallen:
    mov dword [LEAFP+LP_A2], 0x3f666666    ; 0.9
.ml_aux_done:
    mov rcx, rbx
    mov rdx, r12
    mov r8, r13
    call emit_leaf_LEAF
    inc dword [LEAF_CTR]
    cmp r14d, 2
    jne .ml_ret
    inc dword [FALLEN_LEAF_CTR]
.ml_ret:
    add rsp, 64
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

section .rodata
align 16
K4_042       dd 0.42
K4_118       dd 1.18
K4_085       dd 0.85
K4_58        dd 0.58
K4_092       dd 0.92
K4_076       dd 0.76
K4_102       dd 1.02
K4_058       dd 0.58
K4_9         dd 9.0
K4_0105      dd 0.105
K4_005       dd 0.005
K4_0045      dd 0.045
K4_0075      dd 0.075
K4_0035      dd 0.035
K4_0085      dd 0.085
K4_006       dd 0.06
K4_036       dd 0.36
K4_034       dd 0.34
K4_022       dd 0.22
K4_012       dd 0.12
K4_014       dd 0.14
K4_006b      dd 0.06
K4_008       dd 0.08
K4_028       dd 0.28
K4_0095      dd 0.095
K4_0215      dd 0.215
K4_007       dd 0.07
K4_019       dd 0.19
K4_008b      dd 0.08
K4_0055      dd 0.055
K4_004       dd 0.04
K4_023       dd 0.23
K4_011       dd 0.11
K4_003       dd 0.03
K4_020       dd 0.20
K4_30        dd 0.30
K4_002       dd 0.02
K4_104       dd 1.04
K4_050       dd 0.50
K4_025       dd 0.25
K4_ML0       dd 0.118
K4_MLR       dd 0.052
K4_YL0       dd 0.085
K4_YLR       dd 0.040
K4_MW0       dd 0.470
K4_MWR       dd 0.060
K4_YW0       dd 0.380
K4_YWR       dd 0.050
K4_MC0       dd 0.040
K4_MCR       dd 0.040
K4_MCG0      dd 0.150
K4_MCGR      dd 0.095
K4_MCB0      dd 0.020
K4_MCBR      dd 0.035
K4_YC0       dd 0.115
K4_YCR       dd 0.050
K4_YCG0      dd 0.280
K4_YCGR      dd 0.080
K4_YCB0      dd 0.040
K4_YCBR      dd 0.020
K4_SB0       dd 0.28
K4_TW        dd 0.55
K4_FLR       dd 0.24
K4_FL0       dd 0.14
K4_ARR       dd 0.22
K4_AR0       dd 0.06
K4_W0        dd 0.002
K4_WR        dd 0.0035
section .text



; =============================================================================
;  SECTION 5 ? Oranges: hanging placement, rind sphere, calyx, pedicel
; =============================================================================
%define PF_POS    -56
%define PF_DIR    -72
%define PF_U      -88
%define PF_V      -104
%define PF_C      -120
%define PF_OUT    -136
%define PF_TOP    -152
%define PF_T0     -168
%define PF_T1     -184
%define PF_SAVE   -192
%define PF_SEED   -196
%define PF_R      -200
%define PF_Q      -204
%define PF_RIPE   -208
%define PF_FRAME  200

; -----------------------------------------------------------------------------
;  place_fruit(rcx=branch point, rdx=branch dir, r8=U, r9=V)
; -----------------------------------------------------------------------------
place_fruit:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, PF_FRAME
    mov eax, [rcx]
    mov [rbp+PF_POS], eax
    mov eax, [rcx+4]
    mov [rbp+PF_POS+4], eax
    mov eax, [rcx+8]
    mov [rbp+PF_POS+8], eax
    mov eax, [rdx]
    mov [rbp+PF_DIR], eax
    mov eax, [rdx+4]
    mov [rbp+PF_DIR+4], eax
    mov eax, [rdx+8]
    mov [rbp+PF_DIR+8], eax
    mov eax, [r8]
    mov [rbp+PF_U], eax
    mov eax, [r8+4]
    mov [rbp+PF_U+4], eax
    mov eax, [r8+8]
    mov [rbp+PF_U+8], eax
    mov eax, [r9]
    mov [rbp+PF_V], eax
    mov eax, [r9+4]
    mov [rbp+PF_V+4], eax
    mov eax, [r9+8]
    mov [rbp+PF_V+8], eax

    cmp dword [FRUIT_CTR], FRUIT_CAP
    jge .pf_ret

    ; outward horizontal vector from crown axis
    movss xmm0, [rbp+PF_POS]
    subss xmm0, [C_CAN_CX]
    movss xmm1, [rbp+PF_POS+8]
    subss xmm1, [C_CAN_CZ]
    movaps xmm2, xmm0
    mulss xmm2, xmm0
    movaps xmm3, xmm1
    mulss xmm3, xmm1
    addss xmm2, xmm3
    sqrtss xmm2, xmm2
    ucomiss xmm2, [K5_OUTMIN]
    jae .pf_out_ok
    movss xmm0, [rbp+PF_DIR]
    movss xmm1, [rbp+PF_DIR+8]
    movaps xmm2, xmm0
    mulss xmm2, xmm0
    movaps xmm3, xmm1
    mulss xmm3, xmm1
    addss xmm2, xmm3
    sqrtss xmm2, xmm2
    maxss xmm2, [K5_TINY]
.pf_out_ok:
    divss xmm0, xmm2
    divss xmm1, xmm2
    movss [rbp+PF_OUT], xmm0
    mov dword [rbp+PF_OUT+4], 0
    movss [rbp+PF_OUT+8], xmm1

    ; candidate = pos + out*d_out - up*d_down + U*jU + V*jV + dir*jD
    call rand01
    mulss xmm0, [K5_016]
    addss xmm0, [K5_008]
    movss [rbp+PF_T0], xmm0
    call rand01
    mulss xmm0, [K5_014]
    addss xmm0, [K5_014]
    movss [rbp+PF_T0+4], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K5_018]
    movss [rbp+PF_T0+8], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K5_018]
    movss [rbp+PF_T1], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K5_008]
    movss [rbp+PF_T1+4], xmm0
    movss xmm4, [rbp+PF_T0]
    movss xmm5, [rbp+PF_T0+8]
    movss xmm6, [rbp+PF_T1]
    movss xmm7, [rbp+PF_T1+4]
    ; x
    movss xmm0, [rbp+PF_OUT]
    mulss xmm0, xmm4
    movss xmm1, [rbp+PF_U]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+PF_V]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss xmm1, [rbp+PF_DIR]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    addss xmm0, [rbp+PF_POS]
    movss [rbp+PF_C], xmm0
    ; y
    movss xmm0, [rbp+PF_U+4]
    mulss xmm0, xmm5
    movss xmm1, [rbp+PF_V+4]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss xmm1, [rbp+PF_DIR+4]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    addss xmm0, [rbp+PF_POS+4]
    subss xmm0, [rbp+PF_T0+4]
    movss [rbp+PF_C+4], xmm0
    ; z
    movss xmm0, [rbp+PF_OUT+8]
    mulss xmm0, xmm4
    movss xmm1, [rbp+PF_U+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+PF_V+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss xmm1, [rbp+PF_DIR+8]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    addss xmm0, [rbp+PF_POS+8]
    movss [rbp+PF_C+8], xmm0

    ; ---- acceptance tests ----
    movss xmm0, [rbp+PF_C+4]
    ucomiss xmm0, [K5_YMIN]
    jb .pf_ret
    movss xmm0, [rbp+PF_C]
    subss xmm0, [C_CAN_CX]
    mulss xmm0, xmm0
    movss xmm1, [rbp+PF_C+8]
    subss xmm1, [C_CAN_CZ]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    ucomiss xmm0, [K5_TRUNK2]
    jb .pf_ret
    lea rcx, [rbp+PF_C]
    call canopy_q
    movss [rbp+PF_Q], xmm0
    ucomiss xmm0, [K5_QMAX]
    ja .pf_ret
    ucomiss xmm0, [K5_QMIN]
    jae .pf_q_ok
    call rand01
    ucomiss xmm0, [K5_INNERP]
    ja .pf_ret
.pf_q_ok:
    xor r12d, r12d
.pf_dist_loop:
    cmp r12d, [FRUIT_CTR]
    jge .pf_accept
    imul eax, r12d, 16
    lea rdx, [FRUIT_SPOTS]
    add rdx, rax
    movss xmm0, [rdx]
    subss xmm0, [rbp+PF_C]
    mulss xmm0, xmm0
    movss xmm1, [rdx+4]
    subss xmm1, [rbp+PF_C+4]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [rdx+8]
    subss xmm1, [rbp+PF_C+8]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    ucomiss xmm0, [K5_MIND2]
    jb .pf_ret
    inc r12d
    jmp .pf_dist_loop

.pf_accept:
    mov rbx, [CUR]
    mov [rbp+PF_SAVE], rbx
    ; ---- radius & colour ----
    call rand01
    mulss xmm0, [K5_RRANGE]
    addss xmm0, [K5_RMIN]
    movss [rbp+PF_R], xmm0
    call rand01
    ucomiss xmm0, [K5_JUMBO]
    ja .pf_no_jumbo
    movss xmm0, [rbp+PF_R]
    addss xmm0, [K5_JUMBOADD]
    movss [rbp+PF_R], xmm0
.pf_no_jumbo:
    call rand01
    movss [rbp+PF_RIPE], xmm0
    call rand01
    movss [rbp+PF_SEED], xmm0
    call rand01
    movaps xmm5, xmm0                    ; variation random
    movss xmm0, [rbp+PF_RIPE]
    ucomiss xmm0, [K5_GREENP]
    jb .pf_green
    movss xmm0, xmm5
    mulss xmm0, [K5_CRR]
    addss xmm0, [K5_CR0]
    movss [FRUITP+FP_CR], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K5_CGR]
    addss xmm0, [K5_CG0]
    movss [FRUITP+FP_CG], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K5_CBR]
    addss xmm0, [K5_CB0]
    movss [FRUITP+FP_CB], xmm0
    mov dword [FRUITP+FP_RIPE], 0x3f800000
    jmp .pf_col_done
.pf_green:
    movss xmm0, xmm5
    mulss xmm0, [K5_010]
    addss xmm0, [K5_072]
    movss [FRUITP+FP_CR], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K5_008]
    addss xmm0, [K5_050]
    movss [FRUITP+FP_CG], xmm0
    movss xmm0, xmm5
    mulss xmm0, [K5_004]
    addss xmm0, [K5_009]
    movss [FRUITP+FP_CB], xmm0
    mov dword [FRUITP+FP_RIPE], 0x3f000000
.pf_col_done:
    mov eax, [rbp+PF_C]
    mov [FRUITP+FP_CX], eax
    mov eax, [rbp+PF_C+4]
    mov [FRUITP+FP_CY], eax
    mov eax, [rbp+PF_C+8]
    mov [FRUITP+FP_CZ], eax
    mov eax, [rbp+PF_R]
    mov [FRUITP+FP_R], eax
    mov eax, [rbp+PF_SEED]
    mov [FRUITP+FP_SEED], eax
    call rand01
    mulss xmm0, [K5_04]
    addss xmm0, [K5_08]
    movss [FRUITP+FP_VAR], xmm0
    call rand01
    mulss xmm0, [C_2PI]
    movss [FRUITP+FP_PHASE], xmm0

    ; record spot
    imul eax, dword [FRUIT_CTR], 16
    lea rdx, [FRUIT_SPOTS]
    add rdx, rax
    mov eax, [rbp+PF_C]
    mov [rdx], eax
    mov eax, [rbp+PF_C+4]
    mov [rdx+4], eax
    mov eax, [rbp+PF_C+8]
    mov [rdx+8], eax
    mov eax, [rbp+PF_R]
    mov [rdx+12], eax

    ; ---- emit rind sphere (FRUIT buffer) ----
    mov edi, B_FRUIT
    call select_desc
    call emit_fruit_geom

    ; ---- calyx (CALX buffer via wrapper) ----
    lea rcx, [rbp+PF_C]
    movss xmm0, [rbp+PF_R]
    movss xmm1, [rbp+PF_SEED]
    call emit_calyx

    ; ---- pedicel (WOOD buffer) ----
    movss xmm0, [rbp+PF_C]
    movss [rbp+PF_TOP], xmm0
    movss xmm0, [rbp+PF_R]
    mulss xmm0, [K5_TOPR]
    addss xmm0, [rbp+PF_C+4]
    movss [rbp+PF_TOP+4], xmm0
    movss xmm0, [rbp+PF_C+8]
    movss [rbp+PF_TOP+8], xmm0
    mov edi, B_WOOD
    call select_desc
    lea rcx, [rbp+PF_POS]
    lea rdx, [rbp+PF_TOP]
    movss xmm0, [rbp+PF_R]
    mulss xmm0, [K5_STEMR]
    addss xmm0, [K5_STEMBASE]
    call emit_stem

    mov rax, [rbp+PF_SAVE]
    mov [CUR], rax
    inc dword [FRUIT_CTR]

    ; ---- hero anchor scoring ----
    movss xmm0, [rbp+PF_C+4]
    ucomiss xmm0, [K5_ANCHY]
    jb .pf_ret
    movss xmm0, [rbp+PF_Q]
    ucomiss xmm0, [K5_ANCHQ]
    jb .pf_ret
    cmp dword [FRUITP+FP_RIPE], 0x3f800000
    jne .pf_ret
    movss xmm0, [rbp+PF_C]
    subss xmm0, [C_CAN_CX]
    movss xmm1, [rbp+PF_C+4]
    subss xmm1, [C_CAN_CY]
    movss xmm2, [rbp+PF_C+8]
    subss xmm2, [C_CAN_CZ]
    movaps xmm3, xmm0
    mulss xmm3, xmm0
    movaps xmm4, xmm1
    mulss xmm4, xmm1
    addss xmm3, xmm4
    movaps xmm4, xmm2
    mulss xmm4, xmm2
    addss xmm3, xmm4
    sqrtss xmm3, xmm3
    divss xmm0, xmm3
    divss xmm1, xmm3
    divss xmm2, xmm3
    mulss xmm0, [DIRVIEW_X]
    mulss xmm1, [DIRVIEW_Y]
    mulss xmm2, [DIRVIEW_Z]
    addss xmm0, xmm1
    addss xmm0, xmm2
    movss xmm1, [rbp+PF_R]
    mulss xmm1, [K5_SCORER]
    addss xmm0, xmm1
    ucomiss xmm0, [FRUIT_BEST]
    jbe .pf_ret
    movss [FRUIT_BEST], xmm0
    mov eax, [rbp+PF_C]
    mov [ANCH_DATA], eax
    mov eax, [rbp+PF_C+4]
    mov [ANCH_DATA+4], eax
    mov eax, [rbp+PF_C+8]
    mov [ANCH_DATA+8], eax
.pf_ret:
    add rsp, PF_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; -----------------------------------------------------------------------------
;  emit_fruit_geom: rind sphere for FRUITP (CUR must be FRUIT buffer)
; -----------------------------------------------------------------------------
%define FG_BASE  -56
%define FG_PHI   -60
%define FG_SIN   -64
%define FG_COS   -68
%define FG_YAW   -72
%define FG_T0    -88
%define FG_T1    -104
%define FG_SEG   28
%define FG_RINGS 13
%define FG_RINGV 29
%define FG_FRAME 104

emit_fruit_geom:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, FG_FRAME
    mov rax, [CUR]
    mov eax, [rax+BD_VCNT]
    mov [rbp+FG_BASE], eax
    movss xmm0, [FRUITP+FP_SEED]
    mulss xmm0, [C_2PI]
    movss [rbp+FG_YAW], xmm0

    ; ---- top pole ----
    mov eax, [FRUITP+FP_CX]
    mov [TMPV+V_PX], eax
    movss xmm0, [FRUITP+FP_R]
    mulss xmm0, [K5_TOP_DIMPLE]
    addss xmm0, [FRUITP+FP_CY]
    movss [TMPV+V_PY], xmm0
    mov eax, [FRUITP+FP_CZ]
    mov [TMPV+V_PZ], eax
    mov dword [TMPV+V_NX], 0
    mov dword [TMPV+V_NY], 0x3f800000
    mov dword [TMPV+V_NZ], 0
    mov dword [TMPV+V_U], 0x3f000000
    mov dword [TMPV+V_V], 0
    mov dword [rbp+FG_COS], 0x3f800000
    call .fg_put_color
    call vtx_commit

    ; ---- latitude bands i = 1..12 ----
    mov r12d, 1
.fg_ring_loop:
    cmp r12d, 12
    jg .fg_bottom_pole
    cvtsi2ss xmm0, r12d
    mulss xmm0, [C_PI]
    divss xmm0, [K5_13]
    movss [rbp+FG_PHI], xmm0
    call sinf
    movss [rbp+FG_SIN], xmm0
    movss xmm0, [rbp+FG_PHI]
    call cosf
    movss [rbp+FG_COS], xmm0

    xor r13d, r13d
.fg_k_loop:
    cmp r13d, FG_SEG
    jg .fg_k_done
    cvtsi2ss xmm0, r13d
    mulss xmm0, [C_2PI]
    divss xmm0, [K5_20]
    addss xmm0, [rbp+FG_YAW]
    movss [rbp+FG_T1], xmm0
    call sinf
    movss [rbp+FG_T1+8], xmm0
    movss xmm0, [rbp+FG_T1]
    call cosf
    movss [rbp+FG_T1+4], xmm0
    movss xmm0, [rbp+FG_T1]
    mulss xmm0, [C_3]
    movss xmm1, [FRUITP+FP_SEED]
    mulss xmm1, [C_2PI]
    addss xmm0, xmm1
    addss xmm0, [C_1]
    call sinf
    movss [rbp+FG_T1+12], xmm0
    ; radial factor
    movss xmm4, [rbp+FG_SIN]
    movaps xmm5, xmm4
    mulss xmm5, xmm4
    mulss xmm5, [K5_028]
    movss xmm6, [rbp+FG_T1+12]
    mulss xmm6, xmm4
    mulss xmm6, [K5_018]
    addss xmm5, xmm6
    addss xmm5, [C_1]
    mulss xmm4, xmm5
    mulss xmm4, [FRUITP+FP_R]
    movss xmm0, xmm4
    mulss xmm0, [rbp+FG_T1+4]
    addss xmm0, [FRUITP+FP_CX]
    movss [TMPV+V_PX], xmm0
    movss xmm0, xmm4
    mulss xmm0, [rbp+FG_T1+8]
    addss xmm0, [FRUITP+FP_CZ]
    movss [TMPV+V_PZ], xmm0
    ; y with top dimple & bottom navel
    movss xmm0, [rbp+FG_PHI]
    divss xmm0, [K5_030]
    mulss xmm0, xmm0
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, [K5_E]
    call powf
    mulss xmm0, [K5_085D]
    movss [rbp+FG_T0], xmm0
    movss xmm0, [C_PI]
    subss xmm0, [rbp+FG_PHI]
    divss xmm0, [K5_024]
    mulss xmm0, xmm0
    xorps xmm1, xmm1
    subss xmm1, xmm0
    movss xmm0, [K5_E]
    call powf
    mulss xmm0, [K5_065]
    movss xmm1, [rbp+FG_COS]
    mulss xmm1, [K5_094]
    addss xmm1, xmm0
    addss xmm1, [rbp+FG_T0]
    mulss xmm1, [FRUITP+FP_R]
    addss xmm1, [FRUITP+FP_CY]
    movss [TMPV+V_PY], xmm1
    ; normal
    movss xmm0, [rbp+FG_SIN]
    mulss xmm0, [rbp+FG_T1+4]
    movss [TMPV+V_NX], xmm0
    movss xmm0, [rbp+FG_COS]
    movss [TMPV+V_NY], xmm0
    movss xmm0, [rbp+FG_SIN]
    mulss xmm0, [rbp+FG_T1+8]
    movss [TMPV+V_NZ], xmm0
    lea rdi, [TMPV+V_NX]
    call vec_norm
    ; uv
    cvtsi2ss xmm0, r13d
    divss xmm0, [K5_20]
    movss [TMPV+V_U], xmm0
    movss xmm0, [rbp+FG_PHI]
    divss xmm0, [C_PI]
    movss [TMPV+V_V], xmm0
    call .fg_put_color
    call vtx_commit
    inc r13d
    jmp .fg_k_loop
.fg_k_done:
    inc r12d
    jmp .fg_ring_loop

.fg_bottom_pole:
    mov eax, [FRUITP+FP_CX]
    mov [TMPV+V_PX], eax
    movss xmm0, [FRUITP+FP_R]
    mulss xmm0, [K5_BOT_DIMPLE]
    addss xmm0, [FRUITP+FP_CY]
    movss [TMPV+V_PY], xmm0
    mov eax, [FRUITP+FP_CZ]
    mov [TMPV+V_PZ], eax
    mov dword [TMPV+V_NX], 0
    mov dword [TMPV+V_NY], 0xbf800000
    mov dword [TMPV+V_NZ], 0
    mov dword [TMPV+V_U], 0x3f000000
    mov dword [TMPV+V_V], 0x3f800000
    mov dword [rbp+FG_COS], 0xbf800000
    call .fg_put_color
    call vtx_commit

    ; ---- indices ----
    mov r12d, [rbp+FG_BASE]
    xor r13d, r13d
.fg_top_i:
    cmp r13d, FG_SEG
    jge .fg_mid_i_start
    mov edi, r12d
    lea esi, [r12d+r13d+2]              ; ring1 k+1 = base+1+(k+1)
    lea edx, [r12d+r13d+1]              ; ring1 k
    call tri_commit
    inc r13d
    jmp .fg_top_i
.fg_mid_i_start:
    mov r14d, 1
.fg_mid_i:
    cmp r14d, 12
    jge .fg_bottom_i
    mov eax, r14d
    dec eax
    imul eax, eax, FG_RINGV
    lea r15d, [r12d+1]
    add r15d, eax                       ; upBase
    lea ebx, [r15d+FG_RINGV]            ; lowBase
    xor r13d, r13d
.fg_mid_k:
    cmp r13d, FG_SEG
    jge .fg_mid_k_done
    lea eax, [r15d+r13d]
    lea ecx, [rax+1]
    lea r8d, [rbx+r13]
    lea r9d, [r8+1]
    mov edi, eax
    mov esi, ecx
    mov edx, r8d
    call tri_commit
    mov edi, ecx
    mov esi, r9d
    mov edx, r8d
    call tri_commit
    inc r13d
    jmp .fg_mid_k
.fg_mid_k_done:
    inc r14d
    jmp .fg_mid_i

.fg_bottom_i:
    lea r15d, [r12d+1+12*FG_RINGV]
    lea ebx, [r12d+1+11*FG_RINGV]
    xor r13d, r13d
.fg_bot_k:
    cmp r13d, FG_SEG
    jge .fg_done
    lea eax, [rbx+r13]
    lea ecx, [rax+1]
    mov edi, eax
    mov esi, ecx
    mov edx, r15d
    call tri_commit
    inc r13d
    jmp .fg_bot_k
.fg_done:
    add rsp, FG_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.fg_put_color:
    movss xmm4, [rbp+FG_COS]
    mulss xmm4, [K5_010]
    addss xmm4, [K5_095]
    movss xmm0, [FRUITP+FP_CR]
    mulss xmm0, xmm4
    movss [TMPV+V_CR], xmm0
    movss xmm0, [FRUITP+FP_CG]
    mulss xmm0, xmm4
    movss [TMPV+V_CG], xmm0
    movss xmm0, [FRUITP+FP_CB]
    mulss xmm0, xmm4
    movss [TMPV+V_CB], xmm0
    mov eax, [FRUITP+FP_SEED]
    mov [TMPV+V_A0], eax
    mov eax, [FRUITP+FP_VAR]
    mov [TMPV+V_A1], eax
    mov eax, [FRUITP+FP_RIPE]
    mov [TMPV+V_A2], eax
    mov eax, [FRUITP+FP_PHASE]
    mov [TMPV+V_A3], eax
    ret

; -----------------------------------------------------------------------------
;  emit_calyx(rcx=centre, xmm0=R, xmm1=seed)  ? CALX buffer
; -----------------------------------------------------------------------------
%define CX_C     -56
%define CX_ORG   -72
%define CX_F     -88
%define CX_N     -104
%define CX_RAD   -120
%define CX_T0    -144
%define CX_FRAME 136

emit_calyx:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, CX_FRAME
    mov eax, [rcx]
    mov [rbp+CX_C], eax
    mov eax, [rcx+4]
    mov [rbp+CX_C+4], eax
    mov eax, [rcx+8]
    mov [rbp+CX_C+8], eax
    movss [rbp+CX_T0], xmm0
    movss [rbp+CX_T0+4], xmm1
    xor r12d, r12d
.cx_loop:
    cmp r12d, 5
    jge .cx_done
    cvtsi2ss xmm0, r12d
    mulss xmm0, [C_2PI]
    divss xmm0, [K5_5]
    movss xmm1, [rbp+CX_T0+4]
    mulss xmm1, [C_2PI]
    addss xmm0, xmm1
    movss [rbp+CX_T0+8], xmm0
    call sinf
    movss [rbp+CX_T0+12], xmm0
    movss xmm0, [rbp+CX_T0+8]
    call cosf
    movss [rbp+CX_RAD], xmm0
    mov eax, [rbp+CX_T0+12]
    mov [rbp+CX_RAD+8], eax
    mov dword [rbp+CX_RAD+4], 0
    ; origin
    movss xmm4, [rbp+CX_RAD]
    movss xmm5, [rbp+CX_RAD+8]
    movss xmm6, [rbp+CX_T0]
    mulss xmm6, [K5_CXOFF]
    mulss xmm4, xmm6
    addss xmm4, [rbp+CX_C]
    movss [rbp+CX_ORG], xmm4
    movss xmm0, [rbp+CX_T0]
    mulss xmm0, [K5_CXY]
    addss xmm0, [rbp+CX_C+4]
    movss [rbp+CX_ORG+4], xmm0
    mulss xmm5, xmm6
    addss xmm5, [rbp+CX_C+8]
    movss [rbp+CX_ORG+8], xmm5
    ; F
    movss xmm0, [rbp+CX_RAD]
    mulss xmm0, [K5_090]
    movss [rbp+CX_F], xmm0
    mov dword [rbp+CX_F+4], 0x3ea3d70a
    movss xmm0, [rbp+CX_RAD+8]
    mulss xmm0, [K5_090]
    movss [rbp+CX_F+8], xmm0
    lea rdi, [rbp+CX_F]
    call vec_norm
    ; N
    movss xmm0, [rbp+CX_RAD]
    mulss xmm0, [K5_M028]
    movss [rbp+CX_N], xmm0
    mov dword [rbp+CX_N+4], 0x3f59999a
    movss xmm0, [rbp+CX_RAD+8]
    mulss xmm0, [K5_M028]
    movss [rbp+CX_N+8], xmm0
    ; LEAFP
    movss xmm0, [rbp+CX_T0]
    mulss xmm0, [K5_SEPL]
    movss [LEAFP+LP_LEN], xmm0
    movaps xmm5, xmm0
    call rand01
    mulss xmm0, [K5_010]
    addss xmm0, [K5_58]
    mulss xmm0, xmm5
    movss [LEAFP+LP_WID], xmm0
    mov dword [LEAFP+LP_DROOP], 0x3f19999a
    mov dword [LEAFP+LP_TWIST], 0
    mov dword [LEAFP+LP_FOLD], 0x3e4ccccd
    mov dword [LEAFP+LP_ARCH], 0x3e19999a
    mov dword [LEAFP+LP_WAVE], 0x3a83126f
    mov dword [LEAFP+LP_CR], 0x3db851ec
    mov dword [LEAFP+LP_CG], 0x3e428f5c
    mov dword [LEAFP+LP_CB], 0x3d6147ae
    mov dword [LEAFP+LP_TR], 0x3e0f5c29
    mov dword [LEAFP+LP_TG], 0x3e75c28f
    mov dword [LEAFP+LP_TB], 0x3d75c28f
    call rand01
    mulss xmm0, [C_2PI]
    movss [LEAFP+LP_A0], xmm0
    mov dword [LEAFP+LP_A1], 0x3f000000
    mov dword [LEAFP+LP_A2], 0x3f666666
    mov dword [LEAFP+LP_A3], 0
    mov dword [LEAFP+LP_KIND], 0
    mov dword [LEAFP+LP_FLAG], 0
    lea rcx, [rbp+CX_ORG]
    lea rdx, [rbp+CX_F]
    lea r8, [rbp+CX_N]
    call emit_leaf_CALX
    inc r12d
    jmp .cx_loop
.cx_done:
    inc dword [CALX_CTR]
    add rsp, CX_FRAME
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; -----------------------------------------------------------------------------
;  emit_stem(rcx=from, rdx=to, xmm0=radius)  ? pedicel in WOOD buffer
; -----------------------------------------------------------------------------
%define SM_FROM  -56
%define SM_TO    -72
%define SM_DIR   -88
%define SM_U     -104
%define SM_V     -120
%define SM_POS   -136
%define SM_T0    -152
%define SM_LEN   -156
%define SM_RAD   -160
%define SM_RAD2  -164
%define SM_BASE  -168
%define SM_PREV  -172
%define SM_FRAME 152

emit_stem:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, SM_FRAME
    mov eax, [rcx]
    mov [rbp+SM_FROM], eax
    mov eax, [rcx+4]
    mov [rbp+SM_FROM+4], eax
    mov eax, [rcx+8]
    mov [rbp+SM_FROM+8], eax
    mov eax, [rdx]
    mov [rbp+SM_TO], eax
    mov eax, [rdx+4]
    mov [rbp+SM_TO+4], eax
    mov eax, [rdx+8]
    mov [rbp+SM_TO+8], eax
    movss [rbp+SM_RAD], xmm0
    movss xmm0, [rbp+SM_TO]
    subss xmm0, [rbp+SM_FROM]
    movss [rbp+SM_DIR], xmm0
    movss xmm0, [rbp+SM_TO+4]
    subss xmm0, [rbp+SM_FROM+4]
    movss [rbp+SM_DIR+4], xmm0
    movss xmm0, [rbp+SM_TO+8]
    subss xmm0, [rbp+SM_FROM+8]
    movss [rbp+SM_DIR+8], xmm0
    movss xmm0, [rbp+SM_DIR]
    mulss xmm0, xmm0
    movss xmm1, [rbp+SM_DIR+4]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    movss xmm1, [rbp+SM_DIR+8]
    mulss xmm1, xmm1
    addss xmm0, xmm1
    sqrtss xmm0, xmm0
    movss [rbp+SM_LEN], xmm0
    lea rdi, [rbp+SM_DIR]
    call vec_norm
    lea rdi, [rbp+SM_DIR]
    lea rsi, [rbp+SM_U]
    lea rdx, [rbp+SM_V]
    call frame_from_dir
    xor r12d, r12d
    mov dword [rbp+SM_PREV], 0
.sm_ring:
    cmp r12d, 3
    jge .sm_done
    cvtsi2ss xmm0, r12d
    mulss xmm0, [C_HALF]
    movss [rbp+SM_T0], xmm0
    mulss xmm0, [rbp+SM_LEN]
    movss xmm1, [rbp+SM_DIR]
    mulss xmm1, xmm0
    addss xmm1, [rbp+SM_FROM]
    movss [rbp+SM_POS], xmm1
    movss xmm1, [rbp+SM_DIR+4]
    mulss xmm1, xmm0
    addss xmm1, [rbp+SM_FROM+4]
    movss [rbp+SM_POS+4], xmm1
    movss xmm1, [rbp+SM_DIR+8]
    mulss xmm1, xmm0
    addss xmm1, [rbp+SM_FROM+8]
    movss [rbp+SM_POS+8], xmm1
    movss xmm2, [rbp+SM_RAD]
    cmp r12d, 0
    jne .sm_r1
    mulss xmm2, [K5_115]
    jmp .sm_rset
.sm_r1:
    cmp r12d, 1
    jne .sm_r2
    mulss xmm2, [K5_098]
    jmp .sm_rset
.sm_r2:
    mulss xmm2, [K5_082]
.sm_rset:
    movss [rbp+SM_RAD2], xmm2
    mov rax, [CUR]
    mov eax, [rax+BD_VCNT]
    mov [rbp+SM_BASE], eax
    xor r13d, r13d
.sm_k:
    cmp r13d, 4
    jg .sm_k_done
    cvtsi2ss xmm0, r13d
    mulss xmm0, [C_HALFPI]
    movss [rbp+SM_T0+4], xmm0
    call sinf
    movss [rbp+SM_T0+8], xmm0
    movss xmm0, [rbp+SM_T0+4]
    call cosf
    movss [rbp+SM_T0+12], xmm0
    movss xmm4, [rbp+SM_T0+12]
    movss xmm5, [rbp+SM_T0+8]
    movss xmm0, [rbp+SM_U]
    mulss xmm0, xmm4
    movss xmm1, [rbp+SM_V]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+SM_T0+4], xmm0
    movss xmm0, [rbp+SM_U+4]
    mulss xmm0, xmm4
    movss xmm1, [rbp+SM_V+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+SM_T0+8], xmm0
    movss xmm0, [rbp+SM_U+8]
    mulss xmm0, xmm4
    movss xmm1, [rbp+SM_V+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+SM_T0+12], xmm0
    movss xmm6, [rbp+SM_RAD2]
    movss xmm0, [rbp+SM_T0+4]
    mulss xmm0, xmm6
    addss xmm0, [rbp+SM_POS]
    movss [TMPV+V_PX], xmm0
    movss xmm0, [rbp+SM_T0+8]
    mulss xmm0, xmm6
    addss xmm0, [rbp+SM_POS+4]
    movss [TMPV+V_PY], xmm0
    movss xmm0, [rbp+SM_T0+12]
    mulss xmm0, xmm6
    addss xmm0, [rbp+SM_POS+8]
    movss [TMPV+V_PZ], xmm0
    mov eax, [rbp+SM_T0+4]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+SM_T0+8]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+SM_T0+12]
    mov [TMPV+V_NZ], eax
    cvtsi2ss xmm0, r13d
    mulss xmm0, [K5_025]
    movss [TMPV+V_U], xmm0
    movss xmm0, [rbp+SM_T0]
    movss [TMPV+V_V], xmm0
    mov dword [TMPV+V_CR], 0x3ed70a3d
    mov dword [TMPV+V_CG], 0x3f051eb8
    mov dword [TMPV+V_CB], 0x3e99999a
    mov dword [TMPV+V_A0], 0x3e19999a
    mov dword [TMPV+V_A1], 0
    mov dword [TMPV+V_A2], 0x3ecccccd
    mov dword [TMPV+V_A3], 0x3f19999a
    call vtx_commit
    inc r13d
    jmp .sm_k
.sm_k_done:
    test r12d, r12d
    jz .sm_no_conn
    xor ebx, ebx
.sm_i:
    cmp ebx, 4
    jge .sm_no_conn
    mov eax, [rbp+SM_PREV]
    add eax, ebx
    lea ecx, [rax+1]
    mov r8d, [rbp+SM_BASE]
    add r8d, ebx
    lea r9d, [r8+1]
    mov edi, eax
    mov esi, ecx
    mov edx, r8d
    call tri_commit
    mov edi, ecx
    mov esi, r9d
    mov edx, r8d
    call tri_commit
    inc ebx
    jmp .sm_i
.sm_no_conn:
    mov eax, [rbp+SM_BASE]
    mov [rbp+SM_PREV], eax
    inc r12d
    jmp .sm_ring
.sm_done:
    add rsp, SM_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

section .rodata
align 16
K5_OUTMIN   dd 0.08
K5_TINY     dd 0.0001
K5_016      dd 0.16
K5_008      dd 0.08
K5_014      dd 0.14
K5_018      dd 0.18
K5_YMIN     dd 1.25
K5_TRUNK2   dd 0.36
K5_QMAX     dd 1.12
K5_QMIN     dd 0.70
K5_INNERP   dd 0.18
K5_MIND2    dd 0.048
K5_RRANGE   dd 0.034
K5_RMIN     dd 0.060
K5_JUMBO    dd 0.14
K5_JUMBOADD dd 0.008
K5_GREENP   dd 0.12
K5_004      dd 0.04
K5_095      dd 0.95
K5_038      dd 0.38
K5_003      dd 0.03
K5_010      dd 0.10
K5_072      dd 0.72
K5_050      dd 0.50
K5_009      dd 0.09
K5_04       dd 0.4
K5_08       dd 0.8
K5_TOPR     dd 0.895
K5_STEMR    dd 0.055
K5_STEMBASE dd 0.0015
K5_ANCHY    dd 1.75
K5_ANCHQ    dd 0.80
K5_SCORER   dd 0.6
K5_13       dd 13.0
K5_20       dd 28.0
K5_028      dd 0.028
K5_E        dd 2.718281828
K5_030      dd 0.26
K5_085D     dd 0.060
K5_024      dd 0.22
K5_065      dd 0.050
K5_094      dd 0.955
K5_029      dd 0.29
K5_TOP_DIMPLE dd 0.895
K5_BOT_DIMPLE dd -0.905
K5_5        dd 5.0
K5_CXOFF    dd 0.05
K5_CXY      dd 0.900
K5_090      dd 0.90
K5_M028     dd -0.28
K5_SEPL     dd 0.36
K5_58       dd 0.58
K5_115      dd 1.15
K5_098      dd 0.98
K5_082      dd 0.82
K5_025      dd 0.25
K5_CR0      dd 0.905
K5_CRR      dd 0.040
K5_CG0      dd 0.255
K5_CGR      dd 0.050
K5_CB0      dd 0.018
K5_CBR      dd 0.018
section .text


; =============================================================================
;  SECTION 6 ? Orange blossom clusters, five-petal flowers, stamens & buds
; =============================================================================

; -----------------------------------------------------------------------------
;  blossom_cluster(rcx=tip point, rdx=twig dir, r8=U, r9=V)
;  Places 1-3 open flowers and 1-3 buds around the tip.
; -----------------------------------------------------------------------------
%define CC_POS   -56
%define CC_DIR   -72
%define CC_U     -88
%define CC_V     -104
%define CC_OUT   -120
%define CC_AXIS  -136
%define CC_C     -152
%define CC_T0    -168
%define CC_NOPEN -172
%define CC_NBUD  -176
%define CC_NTOT  -180
%define CC_I     -184
%define CC_SCALE -188
%define CC_Q     -192
%define CC_FRAME 168

blossom_cluster:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, CC_FRAME
    mov eax, [rcx]
    mov [rbp+CC_POS], eax
    mov eax, [rcx+4]
    mov [rbp+CC_POS+4], eax
    mov eax, [rcx+8]
    mov [rbp+CC_POS+8], eax
    mov eax, [rdx]
    mov [rbp+CC_DIR], eax
    mov eax, [rdx+4]
    mov [rbp+CC_DIR+4], eax
    mov eax, [rdx+8]
    mov [rbp+CC_DIR+8], eax
    mov eax, [r8]
    mov [rbp+CC_U], eax
    mov eax, [r8+4]
    mov [rbp+CC_U+4], eax
    mov eax, [r8+8]
    mov [rbp+CC_U+8], eax
    mov eax, [r9]
    mov [rbp+CC_V], eax
    mov eax, [r9+4]
    mov [rbp+CC_V+4], eax
    mov eax, [r9+8]
    mov [rbp+CC_V+8], eax

    ; outward horizontal
    movss xmm0, [rbp+CC_POS]
    subss xmm0, [C_CAN_CX]
    movss xmm1, [rbp+CC_POS+8]
    subss xmm1, [C_CAN_CZ]
    movaps xmm2, xmm0
    mulss xmm2, xmm0
    movaps xmm3, xmm1
    mulss xmm3, xmm1
    addss xmm2, xmm3
    sqrtss xmm2, xmm2
    maxss xmm2, [K6_TINY]
    divss xmm0, xmm2
    divss xmm1, xmm2
    movss [rbp+CC_OUT], xmm0
    mov dword [rbp+CC_OUT+4], 0
    movss [rbp+CC_OUT+8], xmm1

    ; counts
    mov dword [rbp+CC_NOPEN], 1
    call rand01
    ucomiss xmm0, [K6_P45]
    ja .bc_no2
    inc dword [rbp+CC_NOPEN]
.bc_no2:
    call rand01
    ucomiss xmm0, [K6_P12]
    ja .bc_no3
    inc dword [rbp+CC_NOPEN]
.bc_no3:
    mov dword [rbp+CC_NBUD], 1
    call rand01
    ucomiss xmm0, [K6_P62]
    ja .bc_nb2
    inc dword [rbp+CC_NBUD]
.bc_nb2:
    call rand01
    ucomiss xmm0, [K6_P28]
    ja .bc_nb3
    inc dword [rbp+CC_NBUD]
.bc_nb3:
    mov eax, [rbp+CC_NOPEN]
    add eax, [rbp+CC_NBUD]
    mov [rbp+CC_NTOT], eax
    mov dword [rbp+CC_I], 0

.bc_loop:
    mov eax, [rbp+CC_I]
    cmp eax, [rbp+CC_NTOT]
    jge .bc_done
    ; offset = U*ju + V*jv + dir*jd + out*jo (small scatter)
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_SC]
    movss [rbp+CC_T0], xmm0             ; ju
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_SC]
    movss [rbp+CC_T0+4], xmm0           ; jv
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_SCD]
    movss [rbp+CC_T0+8], xmm0           ; jd
    call rand01
    mulss xmm0, [K6_SCO]
    movss [rbp+CC_T0+12], xmm0          ; jo
    movss xmm4, [rbp+CC_T0]
    movss xmm5, [rbp+CC_T0+4]
    movss xmm6, [rbp+CC_T0+8]
    movss xmm7, [rbp+CC_T0+12]
    movss xmm0, [rbp+CC_U]
    mulss xmm0, xmm4
    movss xmm1, [rbp+CC_V]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_DIR]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_OUT]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    addss xmm0, [rbp+CC_POS]
    movss [rbp+CC_C], xmm0
    movss xmm0, [rbp+CC_U+4]
    mulss xmm0, xmm4
    movss xmm1, [rbp+CC_V+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_DIR+4]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    addss xmm0, [rbp+CC_POS+4]
    movss [rbp+CC_C+4], xmm0
    movss xmm0, [rbp+CC_U+8]
    mulss xmm0, xmm4
    movss xmm1, [rbp+CC_V+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_DIR+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_OUT+8]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    addss xmm0, [rbp+CC_POS+8]
    movss [rbp+CC_C+8], xmm0

    ; axis = up*0.45 + out*0.55 + dir*0.35 + U*r1 + V*r2
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_AJ]
    movss [rbp+CC_T0], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_AJ]
    movss [rbp+CC_T0+4], xmm0
    movss xmm4, [rbp+CC_T0]
    movss xmm5, [rbp+CC_T0+4]
    movss xmm0, [rbp+CC_OUT]
    mulss xmm0, [K6_A55]
    movss xmm1, [rbp+CC_DIR]
    mulss xmm1, [K6_A35]
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_U]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_V]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+CC_AXIS], xmm0
    movss xmm0, [rbp+CC_OUT+4]
    mulss xmm0, [K6_A55]
    movss xmm1, [rbp+CC_DIR+4]
    mulss xmm1, [K6_A35]
    addss xmm0, xmm1
    addss xmm0, [K6_A45]
    movss xmm1, [rbp+CC_U+4]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_V+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+CC_AXIS+4], xmm0
    movss xmm0, [rbp+CC_OUT+8]
    mulss xmm0, [K6_A55]
    movss xmm1, [rbp+CC_DIR+8]
    mulss xmm1, [K6_A35]
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_U+8]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+CC_V+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+CC_AXIS+8], xmm0
    lea rdi, [rbp+CC_AXIS]
    call vec_norm

    ; open flower or bud?
    mov eax, [rbp+CC_I]
    cmp eax, [rbp+CC_NOPEN]
    jge .bc_bud
    cmp dword [BLOS_CTR], 120
    jge .bc_next
    call rand01
    mulss xmm0, [K6_SRANGE]
    addss xmm0, [K6_SMIN]
    movss [rbp+CC_SCALE], xmm0
    lea rcx, [rbp+CC_C]
    lea rdx, [rbp+CC_AXIS]
    movss xmm0, [rbp+CC_SCALE]
    call emit_blossom_at
    ; anchor scoring
    movss xmm0, [rbp+CC_C+4]
    ucomiss xmm0, [K6_ANCHY]
    jb .bc_next
    lea rcx, [rbp+CC_C]
    call canopy_q
    ucomiss xmm0, [K6_ANCHQ]
    jb .bc_next
    movss xmm0, [rbp+CC_C]
    subss xmm0, [C_CAN_CX]
    movss xmm1, [rbp+CC_C+4]
    subss xmm1, [C_CAN_CY]
    movss xmm2, [rbp+CC_C+8]
    subss xmm2, [C_CAN_CZ]
    movaps xmm3, xmm0
    mulss xmm3, xmm0
    movaps xmm4, xmm1
    mulss xmm4, xmm1
    addss xmm3, xmm4
    movaps xmm4, xmm2
    mulss xmm4, xmm2
    addss xmm3, xmm4
    sqrtss xmm3, xmm3
    divss xmm0, xmm3
    divss xmm1, xmm3
    divss xmm2, xmm3
    mulss xmm0, [DIRVIEW_X]
    mulss xmm1, [DIRVIEW_Y]
    mulss xmm2, [DIRVIEW_Z]
    addss xmm0, xmm1
    addss xmm0, xmm2
    ucomiss xmm0, [BLOS_BEST]
    jbe .bc_next
    movss [BLOS_BEST], xmm0
    mov eax, [rbp+CC_C]
    mov [ANCH_DATA+12], eax
    mov eax, [rbp+CC_C+4]
    mov [ANCH_DATA+16], eax
    mov eax, [rbp+CC_C+8]
    mov [ANCH_DATA+20], eax
    jmp .bc_next
.bc_bud:
    cmp dword [BUD_CTR], 180
    jge .bc_next
    call rand01
    mulss xmm0, [K6_BRANGE]
    addss xmm0, [K6_BMIN]
    movss [rbp+CC_SCALE], xmm0
    lea rcx, [rbp+CC_C]
    lea rdx, [rbp+CC_AXIS]
    movss xmm0, [rbp+CC_SCALE]
    call emit_bud_at
.bc_next:
    inc dword [rbp+CC_I]
    jmp .bc_loop
.bc_done:
    add rsp, CC_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; -----------------------------------------------------------------------------
;  emit_blossom_at(rcx=centre, rdx=axis, xmm0=scale) ? BLOS buffer wrapper
; -----------------------------------------------------------------------------
emit_blossom_at:
    push rbx
    mov rbx, [CUR]
    mov edi, B_BLOS
    call select_desc
    call emit_blossom_geom
    mov [CUR], rbx
    inc dword [BLOS_CTR]
    pop rbx
    ret

%define BLS_C     -56
%define BLS_AX    -72
%define BLS_E1    -88
%define BLS_E2    -104
%define BLS_RAD   -120
%define BLS_F     -136
%define BLS_N     -152
%define BLS_ORG   -168
%define BLS_SD    -184
%define BLS_T0    -200
%define BLS_T1    -216
%define BLS_SCALE -220
%define BLS_FRAME 200

emit_blossom_geom:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, BLS_FRAME
    mov eax, [rcx]
    mov [rbp+BLS_C], eax
    mov eax, [rcx+4]
    mov [rbp+BLS_C+4], eax
    mov eax, [rcx+8]
    mov [rbp+BLS_C+8], eax
    mov eax, [rdx]
    mov [rbp+BLS_AX], eax
    mov eax, [rdx+4]
    mov [rbp+BLS_AX+4], eax
    mov eax, [rdx+8]
    mov [rbp+BLS_AX+8], eax
    movss [rbp+BLS_SCALE], xmm0
    lea rdi, [rbp+BLS_AX]
    call vec_norm
    lea rdi, [rbp+BLS_AX]
    lea rsi, [rbp+BLS_E1]
    lea rdx, [rbp+BLS_E2]
    call frame_from_dir

    ; =========================================================================
    ;  five petals
    ; =========================================================================
    xor r12d, r12d
.bl_petal_loop:
    cmp r12d, 5
    jge .bl_stamens
    cvtsi2ss xmm0, r12d
    mulss xmm0, [C_2PI]
    divss xmm0, [K6_5]
    movss [rbp+BLS_T0], xmm0            ; base angle
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_PJIT]
    addss xmm0, [rbp+BLS_T0]
    movss [rbp+BLS_T0], xmm0
    call sinf
    movss [rbp+BLS_T0+4], xmm0          ; sinA
    movss xmm0, [rbp+BLS_T0]
    call cosf
    movss [rbp+BLS_T0+8], xmm0          ; cosA
    ; radial = e1*cos + e2*sin
    movss xmm4, [rbp+BLS_T0+8]
    movss xmm5, [rbp+BLS_T0+4]
    movss xmm0, [rbp+BLS_E1]
    mulss xmm0, xmm4
    movss xmm1, [rbp+BLS_E2]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+BLS_RAD], xmm0
    movss xmm0, [rbp+BLS_E1+4]
    mulss xmm0, xmm4
    movss xmm1, [rbp+BLS_E2+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+BLS_RAD+4], xmm0
    movss xmm0, [rbp+BLS_E1+8]
    mulss xmm0, xmm4
    movss xmm1, [rbp+BLS_E2+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+BLS_RAD+8], xmm0
    ; origin = C + radial*0.003*scale + axis*0.0015*scale
    movss xmm6, [rbp+BLS_SCALE]
    movss xmm7, xmm6
    mulss xmm7, [K6_ORG1]
    mulss xmm6, [K6_ORG2]
    movss xmm0, [rbp+BLS_RAD]
    mulss xmm0, xmm7
    movss xmm1, [rbp+BLS_AX]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    addss xmm0, [rbp+BLS_C]
    movss [rbp+BLS_ORG], xmm0
    movss xmm0, [rbp+BLS_RAD+4]
    mulss xmm0, xmm7
    movss xmm1, [rbp+BLS_AX+4]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    addss xmm0, [rbp+BLS_C+4]
    movss [rbp+BLS_ORG+4], xmm0
    movss xmm0, [rbp+BLS_RAD+8]
    mulss xmm0, xmm7
    movss xmm1, [rbp+BLS_AX+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    addss xmm0, [rbp+BLS_C+8]
    movss [rbp+BLS_ORG+8], xmm0
    ; F = normalize(radial*0.92 + axis*0.42)
    movss xmm0, [rbp+BLS_RAD]
    mulss xmm0, [K6_FR]
    movss xmm1, [rbp+BLS_AX]
    mulss xmm1, [K6_FA]
    addss xmm0, xmm1
    movss [rbp+BLS_F], xmm0
    movss xmm0, [rbp+BLS_RAD+4]
    mulss xmm0, [K6_FR]
    movss xmm1, [rbp+BLS_AX+4]
    mulss xmm1, [K6_FA]
    addss xmm0, xmm1
    movss [rbp+BLS_F+4], xmm0
    movss xmm0, [rbp+BLS_RAD+8]
    mulss xmm0, [K6_FR]
    movss xmm1, [rbp+BLS_AX+8]
    mulss xmm1, [K6_FA]
    addss xmm0, xmm1
    movss [rbp+BLS_F+8], xmm0
    lea rdi, [rbp+BLS_F]
    call vec_norm
    ; N = axis*0.9 - radial*0.30
    movss xmm0, [rbp+BLS_AX]
    mulss xmm0, [K6_090]
    movss xmm1, [rbp+BLS_RAD]
    mulss xmm1, [K6_M030]
    addss xmm0, xmm1
    movss [rbp+BLS_N], xmm0
    movss xmm0, [rbp+BLS_AX+4]
    mulss xmm0, [K6_090]
    movss xmm1, [rbp+BLS_RAD+4]
    mulss xmm1, [K6_M030]
    addss xmm0, xmm1
    movss [rbp+BLS_N+4], xmm0
    movss xmm0, [rbp+BLS_AX+8]
    mulss xmm0, [K6_090]
    movss xmm1, [rbp+BLS_RAD+8]
    mulss xmm1, [K6_M030]
    addss xmm0, xmm1
    movss [rbp+BLS_N+8], xmm0
    ; LEAFP for petal
    movss xmm0, [rbp+BLS_T0+4]
    ; (sinA unused now)
    call rand01
    mulss xmm0, [K6_PLR]
    addss xmm0, [K6_PL0]
    mulss xmm0, [rbp+BLS_SCALE]
    movss [LEAFP+LP_LEN], xmm0
    call rand01
    mulss xmm0, [K6_PWR]
    addss xmm0, [K6_PW0]
    mulss xmm0, [rbp+BLS_SCALE]
    movss [LEAFP+LP_WID], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_PVAR]
    addss xmm0, [K6_PDROOP]
    movss [LEAFP+LP_DROOP], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_PTW]
    movss [LEAFP+LP_TWIST], xmm0
    mov dword [LEAFP+LP_FOLD], 0x3e800000   ; 0.25
    mov dword [LEAFP+LP_ARCH], 0xbdf5c28f   ; -0.12
    mov dword [LEAFP+LP_WAVE], 0
    mov dword [LEAFP+LP_CR], 0x3f570a3d     ; 0.84
    mov dword [LEAFP+LP_CG], 0x3f666666     ; 0.90
    mov dword [LEAFP+LP_CB], 0x3f23d70a     ; 0.64
    mov dword [LEAFP+LP_TR], 0x3f7c28f6     ; 0.985
    mov dword [LEAFP+LP_TG], 0x3f770a3d     ; 0.965
    mov dword [LEAFP+LP_TB], 0x3f666666     ; 0.90
    call rand01
    mulss xmm0, [C_2PI]
    movss [LEAFP+LP_A0], xmm0
    mov dword [LEAFP+LP_A1], 0x3f800000     ; petal flag
    mov dword [LEAFP+LP_A2], 0x3f733333     ; shade .95
    mov dword [LEAFP+LP_A3], 0x3eb33333     ; flex .35
    mov dword [LEAFP+LP_KIND], 1
    mov dword [LEAFP+LP_FLAG], 0
    lea rcx, [rbp+BLS_ORG]
    lea rdx, [rbp+BLS_F]
    lea r8, [rbp+BLS_N]
    call emit_leaf_BLOS
    inc r12d
    jmp .bl_petal_loop

; =========================================================================
;  stamens + pistil
; =========================================================================
.bl_stamens:
    call rand01
    mulss xmm0, [K6_STNR]
    addss xmm0, [K6_STN0]
    cvtss2si r12d, xmm0
    add r12d, 16                        ; 16..20 stamens
    xor r13d, r13d
.bl_st_loop:
    cmp r13d, r12d
    jge .bl_pistil
    ; az = k*golden + jitter
    cvtsi2ss xmm0, r13d
    mulss xmm0, [C_GOLD]
    movss [rbp+BLS_T0], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_STJ]
    addss xmm0, [rbp+BLS_T0]
    movss [rbp+BLS_T0], xmm0
    call sinf
    movss [rbp+BLS_T0+4], xmm0
    movss xmm0, [rbp+BLS_T0]
    call cosf
    movss [rbp+BLS_T0+8], xmm0
    movss xmm4, [rbp+BLS_T0+8]
    movss xmm5, [rbp+BLS_T0+4]
    ; radial -> BLS_RAD
    movss xmm0, [rbp+BLS_E1]
    mulss xmm0, xmm4
    movss xmm1, [rbp+BLS_E2]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+BLS_RAD], xmm0
    movss xmm0, [rbp+BLS_E1+4]
    mulss xmm0, xmm4
    movss xmm1, [rbp+BLS_E2+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+BLS_RAD+4], xmm0
    movss xmm0, [rbp+BLS_E1+8]
    mulss xmm0, xmm4
    movss xmm1, [rbp+BLS_E2+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+BLS_RAD+8], xmm0
    ; base = C + radial*(rr*0.016*scale) + axis*(0.004*scale)
    call rand01
    mulss xmm0, [K6_STRR]
    addss xmm0, [K6_STR0]
    mulss xmm0, [rbp+BLS_SCALE]
    mulss xmm0, [K6_016]
    movss [rbp+BLS_T1], xmm0
    movss xmm6, [rbp+BLS_SCALE]
    mulss xmm6, [K6_004]
    movss xmm0, [rbp+BLS_RAD]
    mulss xmm0, [rbp+BLS_T1]
    movss xmm1, [rbp+BLS_AX]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    addss xmm0, [rbp+BLS_C]
    movss [STAMENP+ST_OX], xmm0
    movss xmm0, [rbp+BLS_RAD+4]
    mulss xmm0, [rbp+BLS_T1]
    movss xmm1, [rbp+BLS_AX+4]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    addss xmm0, [rbp+BLS_C+4]
    movss [STAMENP+ST_OY], xmm0
    movss xmm0, [rbp+BLS_RAD+8]
    mulss xmm0, [rbp+BLS_T1]
    movss xmm1, [rbp+BLS_AX+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    addss xmm0, [rbp+BLS_C+8]
    movss [STAMENP+ST_OZ], xmm0
    ; dirS = normalize(axis*0.82 + radial*0.42 + rand*0.22)
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_022]
    movss [rbp+BLS_T0+12], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_022]
    movss [rbp+BLS_T1], xmm0
    call rand01
    subss xmm0, [C_HALF]
    mulss xmm0, [K6_022]
    movss [rbp+BLS_T1+4], xmm0
    ; (use T1+8 for third jitter, T1 reused ok)
    movss xmm4, [rbp+BLS_T0+12]
    movss xmm5, [rbp+BLS_T1]
    movss xmm7, [rbp+BLS_T1+4]
    movss xmm0, [rbp+BLS_AX]
    mulss xmm0, [K6_S82]
    movss xmm1, [rbp+BLS_RAD]
    mulss xmm1, [K6_S42]
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_E1]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_E2]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_AX]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    movss [STAMENP+ST_DX], xmm0
    movss xmm0, [rbp+BLS_AX+4]
    mulss xmm0, [K6_S82]
    movss xmm1, [rbp+BLS_RAD+4]
    mulss xmm1, [K6_S42]
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_E1+4]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_E2+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_AX+4]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    movss [STAMENP+ST_DY], xmm0
    movss xmm0, [rbp+BLS_AX+8]
    mulss xmm0, [K6_S82]
    movss xmm1, [rbp+BLS_RAD+8]
    mulss xmm1, [K6_S42]
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_E1+8]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_E2+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss xmm1, [rbp+BLS_AX+8]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    movss [STAMENP+ST_DZ], xmm0
    lea rdi, [STAMENP+ST_DX]
    call vec_norm
    call rand01
    mulss xmm0, [K6_SLR]
    addss xmm0, [K6_SL0]
    mulss xmm0, [rbp+BLS_SCALE]
    movss [STAMENP+ST_LEN], xmm0
    movss xmm0, [rbp+BLS_SCALE]
    mulss xmm0, [K6_SRA]
    movss [STAMENP+ST_R], xmm0
    mov dword [STAMENP+ST_CR], 0x3f666666     ; 0.90
    mov dword [STAMENP+ST_CG], 0x3f5c28f6     ; 0.86
    mov dword [STAMENP+ST_CB], 0x3ed70a3d     ; 0.42
    mov dword [STAMENP+ST_TIPR], 0x3f7ae148   ; 0.98
    mov dword [STAMENP+ST_TIPG], 0x3f2e147b   ; 0.68
    mov dword [STAMENP+ST_TIPB], 0x3da3d70a   ; 0.08
    call rand01
    mulss xmm0, [C_2PI]
    movss [STAMENP+ST_PHASE], xmm0
    mov dword [STAMENP+ST_HEAD], 1
    call emit_stamen
    inc r13d
    jmp .bl_st_loop

.bl_pistil:
    ; central pistil
    movss xmm6, [rbp+BLS_SCALE]
    movss xmm0, [rbp+BLS_AX]
    mulss xmm0, [K6_PI_OFF]
    mulss xmm0, xmm6
    addss xmm0, [rbp+BLS_C]
    movss [STAMENP+ST_OX], xmm0
    movss xmm0, [rbp+BLS_AX+4]
    mulss xmm0, [K6_PI_OFF]
    mulss xmm0, xmm6
    addss xmm0, [rbp+BLS_C+4]
    movss [STAMENP+ST_OY], xmm0
    movss xmm0, [rbp+BLS_AX+8]
    mulss xmm0, [K6_PI_OFF]
    mulss xmm0, xmm6
    addss xmm0, [rbp+BLS_C+8]
    movss [STAMENP+ST_OZ], xmm0
    mov eax, [rbp+BLS_AX]
    mov [STAMENP+ST_DX], eax
    mov eax, [rbp+BLS_AX+4]
    mov [STAMENP+ST_DY], eax
    mov eax, [rbp+BLS_AX+8]
    mov [STAMENP+ST_DZ], eax
    movss xmm0, xmm6
    mulss xmm0, [K6_PI_LEN]
    movss [STAMENP+ST_LEN], xmm0
    movss xmm0, xmm6
    mulss xmm0, [K6_PI_R]
    movss [STAMENP+ST_R], xmm0
    mov dword [STAMENP+ST_CR], 0x3f0f5c29     ; 0.56
    mov dword [STAMENP+ST_CG], 0x3f2e147b     ; 0.68
    mov dword [STAMENP+ST_CB], 0x3e6147ae     ; 0.22
    mov dword [STAMENP+ST_TIPR], 0x3f428f5c   ; 0.76
    mov dword [STAMENP+ST_TIPG], 0x3f47ae14   ; 0.78
    mov dword [STAMENP+ST_TIPB], 0x3e99999a   ; 0.30
    mov dword [STAMENP+ST_PHASE], 0x3e800000
    mov dword [STAMENP+ST_HEAD], 1
    call emit_stamen

    add rsp, BLS_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

; -----------------------------------------------------------------------------
;  emit_stamen: filament tube + anther octahedron from STAMENP into CUR buffer
; -----------------------------------------------------------------------------
%define S2_O     -56
%define S2_D     -72
%define S2_U     -88
%define S2_V     -104
%define S2_P     -120
%define S2_T0    -136
%define S2_T1    -152
%define S2_BASE  -156
%define S2_PREV  -160
%define S2_BASE2 -164
%define S2_FRAME 136

emit_stamen:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, S2_FRAME
    mov eax, [STAMENP+ST_OX]
    mov [rbp+S2_O], eax
    mov eax, [STAMENP+ST_OY]
    mov [rbp+S2_O+4], eax
    mov eax, [STAMENP+ST_OZ]
    mov [rbp+S2_O+8], eax
    mov eax, [STAMENP+ST_DX]
    mov [rbp+S2_D], eax
    mov eax, [STAMENP+ST_DY]
    mov [rbp+S2_D+4], eax
    mov eax, [STAMENP+ST_DZ]
    mov [rbp+S2_D+8], eax
    lea rdi, [rbp+S2_D]
    call vec_norm
    lea rdi, [rbp+S2_D]
    lea rsi, [rbp+S2_U]
    lea rdx, [rbp+S2_V]
    call frame_from_dir
    mov dword [rbp+S2_PREV], 0
    xor r12d, r12d                      ; ring 0..2
.s2_ring:
    cmp r12d, 3
    jge .s2_head
    ; t from table STAM_T
    lea rdx, [STAM_T]
    movss xmm0, [rdx+r12*4]
    movss [rbp+S2_T1], xmm0             ; t
    mulss xmm0, [STAMENP+ST_LEN]
    movss xmm1, [rbp+S2_D]
    mulss xmm1, xmm0
    addss xmm1, [rbp+S2_O]
    movss [rbp+S2_P], xmm1
    movss xmm1, [rbp+S2_D+4]
    mulss xmm1, xmm0
    addss xmm1, [rbp+S2_O+4]
    movss [rbp+S2_P+4], xmm1
    movss xmm1, [rbp+S2_D+8]
    mulss xmm1, xmm0
    addss xmm1, [rbp+S2_O+8]
    movss [rbp+S2_P+8], xmm1
    mov rax, [CUR]
    mov eax, [rax+BD_VCNT]
    mov [rbp+S2_BASE], eax
    xor r13d, r13d                      ; k = 0..3
.s2_k:
    cmp r13d, 4
    jg .s2_k_done
    cvtsi2ss xmm0, r13d
    mulss xmm0, [C_2PI]
    divss xmm0, [K6_3]
    movss [rbp+S2_T0], xmm0
    call sinf
    movss [rbp+S2_T0+4], xmm0
    movss xmm0, [rbp+S2_T0]
    call cosf
    movss [rbp+S2_T0+8], xmm0
    ; radial = u*cos + v*sin -> S2_T0+? use locals T0+... no space? S2_T0 is 16 bytes -136..-121; [T0] angle, [T0+4] sin, [T0+8] cos. Use S2_T1+4..+12 for radial (S2_T1 -152..-141: +4=-148,+8=-144,+12=-140 all free; T1+0 holds t)
    movss xmm4, [rbp+S2_T0+8]
    movss xmm5, [rbp+S2_T0+4]
    movss xmm0, [rbp+S2_U]
    mulss xmm0, xmm4
    movss xmm1, [rbp+S2_V]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+S2_T1+4], xmm0
    movss xmm0, [rbp+S2_U+4]
    mulss xmm0, xmm4
    movss xmm1, [rbp+S2_V+4]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+S2_T1+8], xmm0
    movss xmm0, [rbp+S2_U+8]
    mulss xmm0, xmm4
    movss xmm1, [rbp+S2_V+8]
    mulss xmm1, xmm5
    addss xmm0, xmm1
    movss [rbp+S2_T1+12], xmm0
    ; radius scale RS[ring]
    lea rdx, [STAM_RS]
    movss xmm6, [rdx+r12*4]
    mulss xmm6, [STAMENP+ST_R]
    movss xmm0, [rbp+S2_T1+4]
    mulss xmm0, xmm6
    addss xmm0, [rbp+S2_P]
    movss [TMPV+V_PX], xmm0
    movss xmm0, [rbp+S2_T1+8]
    mulss xmm0, xmm6
    addss xmm0, [rbp+S2_P+4]
    movss [TMPV+V_PY], xmm0
    movss xmm0, [rbp+S2_T1+12]
    mulss xmm0, xmm6
    addss xmm0, [rbp+S2_P+8]
    movss [TMPV+V_PZ], xmm0
    mov eax, [rbp+S2_T1+4]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+S2_T1+8]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+S2_T1+12]
    mov [TMPV+V_NZ], eax
    cvtsi2ss xmm0, r13d
    divss xmm0, [K6_3]
    movss [TMPV+V_U], xmm0
    movss xmm0, [rbp+S2_T1]
    movss [TMPV+V_V], xmm0
    ; colour lerp base -> tip
    movss xmm4, [rbp+S2_T1]
    movss xmm5, [C_1]
    subss xmm5, xmm4
    movss xmm0, [STAMENP+ST_CR]
    mulss xmm0, xmm5
    movss xmm1, [STAMENP+ST_TIPR]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CR], xmm0
    movss xmm0, [STAMENP+ST_CG]
    mulss xmm0, xmm5
    movss xmm1, [STAMENP+ST_TIPG]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CG], xmm0
    movss xmm0, [STAMENP+ST_CB]
    mulss xmm0, xmm5
    movss xmm1, [STAMENP+ST_TIPB]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CB], xmm0
    mov eax, [STAMENP+ST_PHASE]
    mov [TMPV+V_A0], eax
    mov dword [TMPV+V_A1], 0            ; not a petal
    mov dword [TMPV+V_A2], 0x3f733333
    mov dword [TMPV+V_A3], 0
    call vtx_commit
    inc r13d
    jmp .s2_k
.s2_k_done:
    test r12d, r12d
    jz .s2_no_conn
    xor ebx, ebx
.s2_i:
    cmp ebx, 3
    jge .s2_no_conn
    mov eax, [rbp+S2_PREV]
    add eax, ebx
    lea ecx, [rax+1]
    mov r8d, [rbp+S2_BASE]
    add r8d, ebx
    lea r9d, [r8+1]
    mov edi, eax
    mov esi, ecx
    mov edx, r8d
    call tri_commit
    mov edi, ecx
    mov esi, r9d
    mov edx, r8d
    call tri_commit
    inc ebx
    jmp .s2_i
.s2_no_conn:
    mov eax, [rbp+S2_BASE]
    mov [rbp+S2_PREV], eax
    inc r12d
    jmp .s2_ring

.s2_head:
    cmp dword [STAMENP+ST_HEAD], 0
    je .s2_done
    ; centre = O + D*(LEN + r*0.9)
    movss xmm0, [STAMENP+ST_R]
    mulss xmm0, [K6_09]
    addss xmm0, [STAMENP+ST_LEN]
    movss xmm1, [rbp+S2_D]
    mulss xmm1, xmm0
    addss xmm1, [rbp+S2_O]
    movss [rbp+S2_P], xmm1
    movss xmm1, [rbp+S2_D+4]
    mulss xmm1, xmm0
    addss xmm1, [rbp+S2_O+4]
    movss [rbp+S2_P+4], xmm1
    movss xmm1, [rbp+S2_D+8]
    mulss xmm1, xmm0
    addss xmm1, [rbp+S2_O+8]
    movss [rbp+S2_P+8], xmm1
    ; hr = r * 2.4
    movss xmm6, [STAMENP+ST_R]
    mulss xmm6, [K6_HR]
    movss [rbp+S2_T0], xmm6             ; hr
    mov rax, [CUR]
    mov eax, [rax+BD_VCNT]
    mov [rbp+S2_BASE], eax              ; apex index = base..base+5
    ; helper values for 6 vertices: apex, bottom, +U, +V, -U, -V
    ; vertex 0: centre + D*hr*1.7
    movss xmm7, xmm6
    mulss xmm7, [K6_APEX]
    movss xmm0, [rbp+S2_D]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P]
    movss [rbp+S2_T0+4], xmm0
    movss xmm0, [rbp+S2_D+4]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P+4]
    movss [rbp+S2_T0+8], xmm0
    movss xmm0, [rbp+S2_D+8]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P+8]
    movss [rbp+S2_T0+12], xmm0
    ; vertex 1: centre - D*hr*0.9
    movss xmm7, xmm6
    mulss xmm7, [K6_BOT]
    movss xmm0, [rbp+S2_D]
    mulss xmm0, xmm7
    subss xmm0, [rbp+S2_P]              ; store negated? easier compute below
    ; use S2_T1 for bottom pos
    movss xmm0, [rbp+S2_D]
    mulss xmm0, xmm7
    movss [rbp+S2_T1], xmm0             ; dx offset
    movss xmm0, [rbp+S2_D+4]
    mulss xmm0, xmm7
    movss [rbp+S2_T1+4], xmm0
    movss xmm0, [rbp+S2_D+8]
    mulss xmm0, xmm7
    movss [rbp+S2_T1+8], xmm0
    ; emit apex
    mov eax, [rbp+S2_T0+4]
    mov [TMPV+V_PX], eax
    mov eax, [rbp+S2_T0+8]
    mov [TMPV+V_PY], eax
    mov eax, [rbp+S2_T0+12]
    mov [TMPV+V_PZ], eax
    mov eax, [rbp+S2_D]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+S2_D+4]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+S2_D+8]
    mov [TMPV+V_NZ], eax
    call .s2_head_attrs
    call vtx_commit
    ; emit bottom = centre - T1
    movss xmm0, [rbp+S2_P]
    subss xmm0, [rbp+S2_T1]
    movss [TMPV+V_PX], xmm0
    movss xmm0, [rbp+S2_P+4]
    subss xmm0, [rbp+S2_T1+4]
    movss [TMPV+V_PY], xmm0
    movss xmm0, [rbp+S2_P+8]
    subss xmm0, [rbp+S2_T1+8]
    movss [TMPV+V_PZ], xmm0
    mov eax, [rbp+S2_D]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+S2_D+4]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+S2_D+8]
    mov [TMPV+V_NZ], eax
    movss xmm0, [TMPV+V_NX]
    call .s2_head_attrs
    ; negate normal
    mov eax, [TMPV+V_NX]
    xor eax, 0x80000000
    mov [TMPV+V_NX], eax
    mov eax, [TMPV+V_NY]
    xor eax, 0x80000000
    mov [TMPV+V_NY], eax
    mov eax, [TMPV+V_NZ]
    xor eax, 0x80000000
    mov [TMPV+V_NZ], eax
    call vtx_commit
    ; emit +U, +V, -U, -V
    mov r14d, 0
.s2_eq:
    cmp r14d, 4
    jge .s2_head_idx
    cmp r14d, 0
    je .s2_eq_u
    cmp r14d, 1
    je .s2_eq_v
    cmp r14d, 2
    je .s2_eq_nu
    jmp .s2_eq_mv
.s2_eq_u:
    movss xmm7, [rbp+S2_T0]
    movss xmm0, [rbp+S2_U]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P]
    movss [TMPV+V_PX], xmm0
    movss xmm0, [rbp+S2_U+4]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P+4]
    movss [TMPV+V_PY], xmm0
    movss xmm0, [rbp+S2_U+8]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P+8]
    movss [TMPV+V_PZ], xmm0
    mov eax, [rbp+S2_U]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+S2_U+4]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+S2_U+8]
    mov [TMPV+V_NZ], eax
    jmp .s2_eq_emit
.s2_eq_v:
    movss xmm7, [rbp+S2_T0]
    movss xmm0, [rbp+S2_V]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P]
    movss [TMPV+V_PX], xmm0
    movss xmm0, [rbp+S2_V+4]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P+4]
    movss [TMPV+V_PY], xmm0
    movss xmm0, [rbp+S2_V+8]
    mulss xmm0, xmm7
    addss xmm0, [rbp+S2_P+8]
    movss [TMPV+V_PZ], xmm0
    mov eax, [rbp+S2_V]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+S2_V+4]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+S2_V+8]
    mov [TMPV+V_NZ], eax
    jmp .s2_eq_emit
.s2_eq_nu:
    movss xmm7, [rbp+S2_T0]
    movss xmm0, [rbp+S2_U]
    mulss xmm0, xmm7
    movss xmm1, [rbp+S2_P]
    subss xmm1, xmm0
    movss [TMPV+V_PX], xmm1
    movss xmm0, [rbp+S2_U+4]
    mulss xmm0, xmm7
    movss xmm1, [rbp+S2_P+4]
    subss xmm1, xmm0
    movss [TMPV+V_PY], xmm1
    movss xmm0, [rbp+S2_U+8]
    mulss xmm0, xmm7
    movss xmm1, [rbp+S2_P+8]
    subss xmm1, xmm0
    movss [TMPV+V_PZ], xmm1
    mov eax, [rbp+S2_U]
    xor eax, 0x80000000
    mov [TMPV+V_NX], eax
    mov eax, [rbp+S2_U+4]
    xor eax, 0x80000000
    mov [TMPV+V_NY], eax
    mov eax, [rbp+S2_U+8]
    xor eax, 0x80000000
    mov [TMPV+V_NZ], eax
    jmp .s2_eq_emit
.s2_eq_mv:
    ; centre - V*hr
    movss xmm7, [rbp+S2_T0]
    movss xmm0, [rbp+S2_V]
    mulss xmm0, xmm7
    movss xmm1, [rbp+S2_P]
    subss xmm1, xmm0
    movss [TMPV+V_PX], xmm1
    movss xmm0, [rbp+S2_V+4]
    mulss xmm0, xmm7
    movss xmm1, [rbp+S2_P+4]
    subss xmm1, xmm0
    movss [TMPV+V_PY], xmm1
    movss xmm0, [rbp+S2_V+8]
    mulss xmm0, xmm7
    movss xmm1, [rbp+S2_P+8]
    subss xmm1, xmm0
    movss [TMPV+V_PZ], xmm1
    mov eax, [rbp+S2_V]
    xor eax, 0x80000000
    mov [TMPV+V_NX], eax
    mov eax, [rbp+S2_V+4]
    xor eax, 0x80000000
    mov [TMPV+V_NY], eax
    mov eax, [rbp+S2_V+8]
    xor eax, 0x80000000
    mov [TMPV+V_NZ], eax
.s2_eq_emit:
    call .s2_head_attrs
    call vtx_commit
    inc r14d
    jmp .s2_eq
.s2_head_idx:
    ; vertex layout: 0 apex, 1 bottom, 2 +U, 3 +V, 4 -U, 5 -V
    mov r15d, [rbp+S2_BASE]             ; apex
    lea r12d, [r15d+2]                  ; +U
    lea r13d, [r15d+3]                  ; +V
    lea r14d, [r15d+4]                  ; -U
    lea ebx, [r15d+5]                   ; -V
    ; top fan
    mov edi, r15d
    mov esi, r12d
    mov edx, r13d
    call tri_commit
    mov edi, r15d
    mov esi, r13d
    mov edx, r14d
    call tri_commit
    mov edi, r15d
    mov esi, r14d
    mov edx, ebx
    call tri_commit
    mov edi, r15d
    mov esi, ebx
    mov edx, r12d
    call tri_commit
    ; bottom fan
    lea r15d, [r15d+1]                  ; bottom
    mov edi, r15d
    mov esi, r13d
    mov edx, r12d
    call tri_commit
    mov edi, r15d
    mov esi, r14d
    mov edx, r13d
    call tri_commit
    mov edi, r15d
    mov esi, ebx
    mov edx, r14d
    call tri_commit
    mov edi, r15d
    mov esi, r12d
    mov edx, ebx
    call tri_commit
.s2_done:
    add rsp, S2_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.s2_head_attrs:
    mov eax, [STAMENP+ST_TIPR]
    mov [TMPV+V_CR], eax
    mov eax, [STAMENP+ST_TIPG]
    mov [TMPV+V_CG], eax
    mov eax, [STAMENP+ST_TIPB]
    mov [TMPV+V_CB], eax
    mov eax, [STAMENP+ST_PHASE]
    mov [TMPV+V_A0], eax
    mov dword [TMPV+V_A1], 0
    mov dword [TMPV+V_A2], 0x3f733333
    mov dword [TMPV+V_A3], 0
    mov dword [TMPV+V_U], 0x3f000000
    mov dword [TMPV+V_V], 0x3f000000
    ret

; -----------------------------------------------------------------------------
;  emit_bud_at(rcx=centre, rdx=axis, xmm0=scale) ? BUDD buffer wrapper
; -----------------------------------------------------------------------------
emit_bud_at:
    push rbx
    mov rbx, [CUR]
    mov edi, B_BUDD
    call select_desc
    call emit_bud_geom
    mov [CUR], rbx
    inc dword [BUD_CTR]
    pop rbx
    ret

%define BD_C    -56
%define BD_A    -72
%define BD_U    -88
%define BD_V    -104
%define BD_P    -120
%define BD_T0   -136
%define BD_T1   -152
%define BD_HL   -156
%define BD_R    -160
%define BD_BASE -164
%define BD_PREV -168
%define BD_SEED -172
%define BD_FRAME 136
%define BD_SEGS 8
%define BD_RINGV 9

emit_bud_geom:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, BD_FRAME
    mov eax, [rcx]
    mov [rbp+BD_C], eax
    mov eax, [rcx+4]
    mov [rbp+BD_C+4], eax
    mov eax, [rcx+8]
    mov [rbp+BD_C+8], eax
    mov eax, [rdx]
    mov [rbp+BD_A], eax
    mov eax, [rdx+4]
    mov [rbp+BD_A+4], eax
    mov eax, [rdx+8]
    mov [rbp+BD_A+8], eax
    lea rdi, [rbp+BD_A]
    call vec_norm
    lea rdi, [rbp+BD_A]
    lea rsi, [rbp+BD_U]
    lea rdx, [rbp+BD_V]
    call frame_from_dir
    movss xmm1, [K6_BHALF]
    mulss xmm1, xmm0
    movss [rbp+BD_HL], xmm1
    mulss xmm0, [K6_BRAD]
    movss [rbp+BD_R], xmm0
    call rand01
    movss [rbp+BD_SEED], xmm0

    ; top pole (+halfLen*0.98)
    movss xmm7, [rbp+BD_HL]
    mulss xmm7, [K6_098]
    movss xmm0, [rbp+BD_A]
    mulss xmm0, xmm7
    addss xmm0, [rbp+BD_C]
    movss [TMPV+V_PX], xmm0
    movss xmm0, [rbp+BD_A+4]
    mulss xmm0, xmm7
    addss xmm0, [rbp+BD_C+4]
    movss [TMPV+V_PY], xmm0
    movss xmm0, [rbp+BD_A+8]
    mulss xmm0, xmm7
    addss xmm0, [rbp+BD_C+8]
    movss [TMPV+V_PZ], xmm0
    mov eax, [rbp+BD_A]
    mov [TMPV+V_NX], eax
    mov eax, [rbp+BD_A+4]
    mov [TMPV+V_NY], eax
    mov eax, [rbp+BD_A+8]
    mov [TMPV+V_NZ], eax
    call .bd_attrs_tip
    call vtx_commit

    ; latitude rings i = 1..4 (phi = i*pi/5)
    mov r12d, 1
.bd_ring_loop:
    cmp r12d, 4
    jg .bd_bottom_pole
    cvtsi2ss xmm0, r12d
    mulss xmm0, [C_PI]
    divss xmm0, [K6_5]
    movss [rbp+BD_T0], xmm0             ; phi
    call sinf
    movss [rbp+BD_T0+4], xmm0           ; sinPhi
    movss xmm0, [rbp+BD_T0]
    call cosf
    movss [rbp+BD_T0+8], xmm0           ; cosPhi
    ; radial factor = R * sinPhi^0.72 * (0.88 - 0.14*cosPhi)
    movss xmm0, [rbp+BD_T0+4]
    movss xmm1, [K6_072]
    call powf
    movss xmm1, [rbp+BD_T0+8]
    mulss xmm1, [K6_014]
    movss xmm2, [K6_088]
    subss xmm2, xmm1
    mulss xmm0, xmm2
    mulss xmm0, [rbp+BD_R]
    movss [rbp+BD_T0+12], xmm0          ; rho
    xor r13d, r13d
.bd_k_loop:
    cmp r13d, BD_SEGS
    jg .bd_k_done
    cvtsi2ss xmm0, r13d
    mulss xmm0, [C_2PI]
    divss xmm0, [K6_8]
    movss [rbp+BD_T1], xmm0             ; theta
    call sinf
    movss [rbp+BD_T1+4], xmm0
    movss xmm0, [rbp+BD_T1]
    call cosf
    movss [rbp+BD_T1+8], xmm0
    ; rib = 1 + 0.055*sin(5theta + seed*2pi)
    movss xmm0, [rbp+BD_T1]
    mulss xmm0, [K6_5]
    movss xmm1, [rbp+BD_SEED]
    mulss xmm1, [C_2PI]
    addss xmm0, xmm1
    call sinf
    mulss xmm0, [K6_RIB]
    addss xmm0, [C_1]
    movss xmm4, [rbp+BD_T0+12]
    mulss xmm4, xmm0                    ; rho
    ; radial xy in frame = (cos, sin) -> world: U*cos + V*sin, scaled rho
    movss xmm5, [rbp+BD_T1+8]           ; cosT
    movss xmm6, [rbp+BD_T1+4]           ; sinT
    movss xmm0, [rbp+BD_U]
    mulss xmm0, xmm5
    movss xmm1, [rbp+BD_V]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss [rbp+BD_T1+8], xmm0           ; radial world x (overwrites cosT, fine)
    movss xmm0, [rbp+BD_U+4]
    mulss xmm0, xmm5
    movss xmm1, [rbp+BD_V+4]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss [rbp+BD_T1+12], xmm0          ; radial world y (T1+12.. wait T1 -152..-141 gives +12=-140; ok)
    movss xmm0, [rbp+BD_U+8]
    mulss xmm0, xmm5
    movss xmm1, [rbp+BD_V+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    movss [rbp+BD_P], xmm0              ; arbitrary store for radial z? P at -120 used later; careful!
    ; We need radial z; use a free local. Reuse STAMENP? no. Use [rbp-176]? BD_FRAME 136 -> rsp=rbp-176; -176 is rsp boundary, not safe.
    ; Instead store radial z in BD_T1+16? T1 at -152; +16=-136 collides T0 at -136..-121. So can't.
    ; Recompute radial z after position to keep simple:
    movss xmm7, [rbp+BD_T1+8]           ; rad x
    movss xmm8, [rbp+BD_T1+12]          ; rad y
    mulss xmm7, xmm4
    addss xmm7, [rbp+BD_C]
    movss [TMPV+V_PX], xmm7
    ; y coordinate = center + axis*(halfLen*cosPhi) + radialY*rho
    movss xmm7, [rbp+BD_HL]
    mulss xmm7, [rbp+BD_T0+8]
    movss xmm9, [rbp+BD_A+4]
    mulss xmm9, xmm7
    addss xmm9, [rbp+BD_C+4]
    mulss xmm8, xmm4
    addss xmm8, xmm9
    movss [TMPV+V_PY], xmm8
    ; z: recompute radial z
    movss xmm0, [rbp+BD_U+8]
    mulss xmm0, xmm5
    movss xmm1, [rbp+BD_V+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    mulss xmm0, xmm4
    addss xmm0, [rbp+BD_C+8]
    movss xmm7, [rbp+BD_HL]
    mulss xmm7, [rbp+BD_T0+8]
    movss xmm1, [rbp+BD_A+8]
    mulss xmm1, xmm7
    addss xmm0, xmm1
    movss [TMPV+V_PZ], xmm0
    ; normal = normalize(radial*sinPhi + axis*cosPhi*1.15)
    movss xmm7, [rbp+BD_T0+4]           ; sinPhi
    movss xmm8, [rbp+BD_T1+8]           ; rad x
    mulss xmm8, xmm7
    movss xmm9, [rbp+BD_T0+8]
    mulss xmm9, [K6_115]
    movss xmm0, [rbp+BD_A]
    mulss xmm0, xmm9
    addss xmm0, xmm8
    movss [TMPV+V_NX], xmm0
    movss xmm8, [rbp+BD_T1+12]          ; rad y
    mulss xmm8, xmm7
    movss xmm0, [rbp+BD_A+4]
    mulss xmm0, xmm9
    addss xmm0, xmm8
    movss [TMPV+V_NY], xmm0
    movss xmm0, [rbp+BD_U+8]
    mulss xmm0, xmm5
    movss xmm1, [rbp+BD_V+8]
    mulss xmm1, xmm6
    addss xmm0, xmm1
    mulss xmm0, xmm7
    movss xmm1, [rbp+BD_A+8]
    mulss xmm1, xmm9
    addss xmm0, xmm1
    movss [TMPV+V_NZ], xmm0
    lea rdi, [TMPV+V_NX]
    call vec_norm
    ; uv
    cvtsi2ss xmm0, r13d
    divss xmm0, [K6_8]
    movss [TMPV+V_U], xmm0
    movss xmm0, [rbp+BD_T0]
    divss xmm0, [C_PI]
    movss [TMPV+V_V], xmm0
    ; colour: white tip -> green base, w = clamp(cos*0.6+0.55)
    movss xmm4, [rbp+BD_T0+8]
    mulss xmm4, [K6_06]
    addss xmm4, [K6_055]
    xorps xmm5, xmm5
    maxss xmm4, xmm5
    minss xmm4, [C_1]
    movss xmm5, [C_1]
    subss xmm5, xmm4
    movss xmm0, [K6_G_R]
    mulss xmm0, xmm5
    movss xmm1, [K6_W_R]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CR], xmm0
    movss xmm0, [K6_G_G]
    mulss xmm0, xmm5
    movss xmm1, [K6_W_G]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CG], xmm0
    movss xmm0, [K6_G_B]
    mulss xmm0, xmm5
    movss xmm1, [K6_W_B]
    mulss xmm1, xmm4
    addss xmm0, xmm1
    movss [TMPV+V_CB], xmm0
    mov eax, [rbp+BD_SEED]
    mov [TMPV+V_A0], eax
    mov dword [TMPV+V_A1], 0x3f800000
    mov dword [TMPV+V_A2], 0x3f733333
    mov dword [TMPV+V_A3], 0
    call vtx_commit
    inc r13d
    jmp .bd_k_loop
.bd_k_done:
    inc r12d
    jmp .bd_ring_loop

.bd_bottom_pole:
    movss xmm7, [rbp+BD_HL]
    mulss xmm7, [K6_BDBOT]
    movss xmm0, [rbp+BD_A]
    mulss xmm0, xmm7
    addss xmm0, [rbp+BD_C]
    movss [TMPV+V_PX], xmm0
    movss xmm0, [rbp+BD_A+4]
    mulss xmm0, xmm7
    addss xmm0, [rbp+BD_C+4]
    movss [TMPV+V_PY], xmm0
    movss xmm0, [rbp+BD_A+8]
    mulss xmm0, xmm7
    addss xmm0, [rbp+BD_C+8]
    movss [TMPV+V_PZ], xmm0
    mov eax, [rbp+BD_A]
    xor eax, 0x80000000
    mov [TMPV+V_NX], eax
    mov eax, [rbp+BD_A+4]
    xor eax, 0x80000000
    mov [TMPV+V_NY], eax
    mov eax, [rbp+BD_A+8]
    xor eax, 0x80000000
    mov [TMPV+V_NZ], eax
    movss xmm4, [K6_G_R]
    movss [TMPV+V_CR], xmm4
    movss xmm4, [K6_G_G]
    movss [TMPV+V_CG], xmm4
    movss xmm4, [K6_G_B]
    movss [TMPV+V_CB], xmm4
    mov eax, [rbp+BD_SEED]
    mov [TMPV+V_A0], eax
    mov dword [TMPV+V_A1], 0x3f800000
    mov dword [TMPV+V_A2], 0x3f733333
    mov dword [TMPV+V_A3], 0
    call vtx_commit

    ; ---- indices ----
    mov rax, [CUR]
    mov eax, [rax+BD_VCNT]
    sub eax, 38
    mov r15d, eax                       ; base = VCNT - 38
    ; top fan
    xor r13d, r13d
.bd_top_i:
    cmp r13d, BD_SEGS
    jge .bd_mid_start
    mov edi, r15d
    lea esi, [r15d+r13d+2]
    lea edx, [r15d+r13d+1]
    call tri_commit
    inc r13d
    jmp .bd_top_i
.bd_mid_start:
    mov r14d, 1
.bd_mid:
    cmp r14d, 4
    jge .bd_bot_i
    mov eax, r14d
    dec eax
    imul eax, eax, BD_RINGV
    lea ebx, [r15d+1]
    add ebx, eax                        ; upBase (preserved)
    lea r10d, [ebx+BD_RINGV]            ; lowBase (tri_commit preserves r10)
    xor r13d, r13d
.bd_mid_k:
    cmp r13d, BD_SEGS
    jge .bd_mid_kdone
    ; tri(up k, up k+1, low k)
    lea edi, [ebx+r13d]
    lea esi, [rdi+1]
    lea edx, [r10d+r13d]
    call tri_commit
    ; tri(up k+1, low k+1, low k)
    lea edi, [ebx+r13d+1]
    lea esi, [r10d+r13d+1]
    lea edx, [r10d+r13d]
    call tri_commit
    inc r13d
    jmp .bd_mid_k
.bd_mid_kdone:
    inc r14d
    jmp .bd_mid
.bd_bot_i:
    lea ebx, [r15d+1+3*BD_RINGV]        ; last ring base (ring 4)
    lea r10d, [r15d+37]                 ; bottom pole
    xor r13d, r13d
.bd_bot_k:
    cmp r13d, BD_SEGS
    jge .bd_done
    lea edi, [ebx+r13d]
    lea esi, [rdi+1]
    mov edx, r10d
    call tri_commit
    inc r13d
    jmp .bd_bot_k
.bd_done:
    add rsp, BD_FRAME
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.bd_attrs_tip:
    movss xmm4, [K6_W_R]
    movss [TMPV+V_CR], xmm4
    movss xmm4, [K6_W_G]
    movss [TMPV+V_CG], xmm4
    movss xmm4, [K6_W_B]
    movss [TMPV+V_CB], xmm4
    mov eax, [rbp+BD_SEED]
    mov [TMPV+V_A0], eax
    mov dword [TMPV+V_A1], 0x3f800000
    mov dword [TMPV+V_A2], 0x3f733333
    mov dword [TMPV+V_A3], 0
    mov dword [TMPV+V_U], 0x3f000000
    mov dword [TMPV+V_V], 0
    ret

section .rodata
align 16
STAM_T      dd 0.0, 0.55, 1.0
STAM_RS     dd 1.0, 0.85, 0.70
K6_TINY     dd 0.0001
K6_P45      dd 0.45
K6_P12      dd 0.12
K6_P62      dd 0.62
K6_P28      dd 0.28
K6_SC       dd 0.085
K6_SCD      dd 0.065
K6_SCO      dd 0.03
K6_AJ       dd 0.55
K6_A55      dd 0.55
K6_A35      dd 0.35
K6_A45      dd 0.45
K6_SRANGE   dd 0.24
K6_SMIN     dd 0.92
K6_ANCHY    dd 2.10
K6_ANCHQ    dd 0.84
K6_BRANGE   dd 0.35
K6_BMIN     dd 0.80
K6_5        dd 5.0
K6_PJIT     dd 0.22
K6_ORG1     dd 0.003
K6_ORG2     dd 0.0015
K6_FR       dd 0.92
K6_FA       dd 0.42
K6_090      dd 0.90
K6_M030     dd -0.30
K6_PLR      dd 0.0049
K6_PL0      dd 0.0385
K6_PWR      dd 0.0040
K6_PW0      dd 0.0300
K6_PVAR     dd 0.08
K6_PDROOP   dd -0.10
K6_PTW      dd 0.25
K6_STNR     dd 0.005
K6_STN0     dd 0.016
K6_STJ      dd 0.7
K6_STRR     dd 0.55
K6_STR0     dd 0.18
K6_016      dd 0.016
K6_004      dd 0.004
K6_022      dd 0.22
K6_S82      dd 0.82
K6_S42      dd 0.42
K6_SLR      dd 0.010
K6_SL0      dd 0.017
K6_SRA      dd 0.00085
K6_PI_OFF   dd 0.010
K6_PI_LEN   dd 0.014
K6_PI_R     dd 0.0026
K6_3        dd 3.0
K6_09       dd 0.9
K6_HR       dd 2.4
K6_APEX     dd 1.7
K6_BOT      dd 0.9
K6_6        dd 6.0
K6_098      dd 0.98
K6_072      dd 0.72
K6_014      dd 0.14
K6_088      dd 0.88
K6_8        dd 8.0
K6_RIB      dd 0.055
K6_115      dd 1.15
K6_06       dd 0.6
K6_055      dd 0.55
K6_G_R      dd 0.42
K6_G_G      dd 0.56
K6_G_B      dd 0.22
K6_W_R      dd 0.95
K6_W_G      dd 0.93
K6_W_B      dd 0.83
K6_BHALF    dd 0.021
K6_BRAD     dd 0.011
K6_BDBOT    dd -0.85
section .text


; =============================================================================
;  SECTION 8 ? Command line, file assembly & entry point
; =============================================================================
section .data
align 8
FILE_HDR:   db "ORANGEA1"
            dd 1, 0, 0, 0          ; version, seed, chunkCount, reserved

section .text

; skip_spaces(rcx=ptr) -> rax = first non-space
skip_spaces:
    mov rax, rcx
.ss_loop:
    movzx edx, byte [rax]
    cmp dl, ' '
    je .ss_next
    cmp dl, 9
    je .ss_next
    ret
.ss_next:
    inc rax
    jmp .ss_loop

; skip_token(rcx=ptr) -> rax = pointer just after token (quotes handled)
skip_token:
    mov rax, rcx
    cmp byte [rax], '"'
    jne .st_plain
    inc rax
.st_qloop:
    movzx edx, byte [rax]
    test dl, dl
    jz .st_done
    cmp dl, '"'
    je .st_after_quote
    inc rax
    jmp .st_qloop
.st_after_quote:
    inc rax
    ret
.st_plain:
    movzx edx, byte [rax]
    test dl, dl
    jz .st_done
    cmp dl, ' '
    je .st_done
    cmp dl, 9
    je .st_done
    inc rax
    jmp .st_plain
.st_done:
    ret

; -----------------------------------------------------------------------------
;  main: parse args, open output, grow the tree, flush all chunks
; -----------------------------------------------------------------------------
main:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88

    ; ---- defaults ----
    mov r13, 0x000000005EED1E55           ; default seed
    lea r14, [DEFAULT_OUT]

    ; ---- command line ----
    call GetCommandLineA
    mov rcx, rax
    call skip_token                      ; skip exe path
    mov rcx, rax
    call skip_spaces
    mov r12, rax
    movzx eax, byte [r12]
    test al, al
    jz .args_done
    ; numeric seed only if first char is a digit
    cmp al, '0'
    jb .maybe_path
    cmp al, '9'
    ja .maybe_path
    ; hex if starts with 0x / 0X
    cmp al, '0'
    jne .dec_parse
    movzx eax, byte [r12+1]
    cmp al, 'x'
    je .hex_parse
    cmp al, 'X'
    je .hex_parse
.dec_parse:
    xor r13, r13
    mov rcx, r12
.dec_loop:
    movzx eax, byte [rcx]
    sub eax, '0'
    cmp eax, 9
    ja .seed_done
    imul r13, r13, 10
    add r13, rax
    inc rcx
    jmp .dec_loop
.hex_parse:
    add rcx, 2
    xor r13, r13
.hex_loop:
    movzx eax, byte [rcx]
    cmp al, '9'
    jbe .hex_digit
    or al, 0x20
    cmp al, 'a'
    jb .seed_done
    cmp al, 'f'
    ja .seed_done
    sub al, 'a' - 10
    jmp .hex_acc
.hex_digit:
    sub al, '0'
.hex_acc:
    shl r13, 4
    movzx eax, al
    add r13, rax
    inc rcx
    jmp .hex_loop
.seed_done:
    ; rcx = after token; skip spaces to optional path
    mov rcx, r12
    call skip_token
    mov rcx, rax
    call skip_spaces
    mov r14, rax
    movzx eax, byte [r14]
    test al, al
    jz .args_done
    jmp .strip_quotes
.maybe_path:
    mov r14, r12
.strip_quotes:
    cmp byte [r14], '"'
    jne .args_done
    inc r14
    mov rcx, r14
.sq_loop:
    movzx eax, byte [rcx]
    test al, al
    jz .args_done
    cmp al, '"'
    je .sq_found
    inc rcx
    jmp .sq_loop
.sq_found:
    mov byte [rcx], 0
.args_done:
    mov [SEED_VAL], r13
    mov [OUTPATH_PTR], r14

    ; ---- create output file ----
    mov rcx, r14
    mov edx, 0x40000000                  ; GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov qword [rsp+32], 2                ; CREATE_ALWAYS
    mov qword [rsp+40], 0x80             ; FILE_ATTRIBUTE_NORMAL
    mov qword [rsp+48], 0
    call CreateFileA
    cmp rax, -1
    je .fail
    mov [HANDLE], rax

    ; ---- header placeholder (chunk count patched at the end) ----
    mov eax, [SEED_VAL]
    mov [FILE_HDR+12], eax
    mov dword [FILE_HDR+16], 0
    lea rcx, [FILE_HDR]
    mov edx, 24
    call file_write

    ; ---- seed RNG ----
    mov rax, [SEED_VAL]
    test rax, rax
    jnz .rng_ok
    mov rax, 0x9E3779B97F4A7C15
.rng_ok:
    mov [RNGSTATE], rax
    mov ecx, 12
.warm:
    call rng_next
    dec ecx
    jnz .warm

    ; ---- grow everything ----
    mov edi, B_WOOD
    call select_desc
    call grow_trunk
    call grow_roots

    ; ---- flush geometry chunks ----
    xor ebx, ebx
.chunk_loop:
    cmp ebx, 6
    jge .meta_chunks
    mov edi, ebx
    call write_chunk
    inc ebx
    jmp .chunk_loop

.meta_chunks:
    ; STAT payload: 16 dwords
    mov eax, [BRANCH_CTR]
    mov [STAT_DATA+0], eax
    mov eax, [LEAF_CTR]
    mov [STAT_DATA+4], eax
    mov eax, [FRUIT_CTR]
    mov [STAT_DATA+8], eax
    mov eax, [BLOS_CTR]
    mov [STAT_DATA+12], eax
    mov eax, [BUD_CTR]
    mov [STAT_DATA+16], eax
    mov eax, [CALX_CTR]
    mov [STAT_DATA+36], eax
    lea rdi, [CHK_STAT]
    lea rsi, [STAT_DATA]
    mov edx, 64
    call raw_chunk
    ; ANCH payload: fruit anchor, blossom anchor, crown centre, trunk base
    mov eax, [C_CAN_CX]
    mov [ANCH_DATA+24], eax
    mov eax, [C_CAN_CY]
    mov [ANCH_DATA+28], eax
    mov eax, [C_CAN_CZ]
    mov [ANCH_DATA+32], eax
    mov dword [ANCH_DATA+36], 0x3ca3d70a   ; 0.02
    mov dword [ANCH_DATA+40], 0x3e800000   ; 0.25
    mov dword [ANCH_DATA+44], 0
    lea rdi, [CHK_ANCH]
    lea rsi, [ANCH_DATA]
    mov edx, 64
    call raw_chunk

    ; ---- patch chunk count at header offset 16 ----
    mov rcx, [HANDLE]
    mov edx, 16
    xor r8d, r8d
    xor r9d, r9d                         ; FILE_BEGIN
    call SetFilePointer
    lea rcx, [CHUNKCNT]
    mov edx, 4
    call file_write
    mov rcx, [HANDLE]
    call CloseHandle
    xor ecx, ecx
    call ExitProcess
.fail:
    mov ecx, 2
    call ExitProcess

; =============================================================================
;  END OF PROGRAM
; =============================================================================



