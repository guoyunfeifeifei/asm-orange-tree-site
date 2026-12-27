import * as THREE from 'three';

const hex = (h) => new THREE.Color(h);

/**
 * Tree-only studio: warm low sun, cool fill, soft paper-like backdrop sweep
 * for contact shadow. Nothing in this scene but the orange tree and its light.
 */
export function createEnvironment(scene, renderer, materials, shared) {
  const sunDir = new THREE.Vector3(-0.62, 0.62, 0.34).normalize();
  const sunTarget = new THREE.Vector3(0.1, 2.2, 0.0);

  // key light — late-afternoon gold
  const sun = new THREE.DirectionalLight(0xffd0a0, 3.65);
  sun.position.copy(sunDir).multiplyScalar(25).add(sunTarget);
  sun.target.position.copy(sunTarget);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.camera.left = -5.2;
  sun.shadow.camera.right = 5.2;
  sun.shadow.camera.top = 5.4;
  sun.shadow.camera.bottom = -4.6;
  sun.shadow.camera.near = 4.0;
  sun.shadow.camera.far = 42;
  sun.shadow.bias = -0.00035;
  sun.shadow.normalBias = 0.026;
  sun.shadow.radius = 3.2;
  scene.add(sun, sun.target);

  // cool sky fill from the opposite quarter
  const fill = new THREE.DirectionalLight(0xbdd4ff, 0.62);
  fill.position.set(8.5, 5.0, 8.0);
  fill.target.position.set(0, 2.3, 0);
  scene.add(fill, fill.target);

  const hemi = new THREE.HemisphereLight(0xdbe7f6, 0x9c805b, 1.02);
  scene.add(hemi);

  // seamless cyclorama: warm paper gradient with a soft low-sun glow
  const horizon = hex('#ddcfbb');
  scene.background = horizon.clone();
  scene.fog = new THREE.Fog(horizon, 17, 48);

  const backdrop = new THREE.Mesh(
    new THREE.SphereGeometry(180, 48, 24),
    new THREE.ShaderMaterial({
      side: THREE.BackSide,
      depthWrite: false,
      fog: false,
      uniforms: {
        cTop: { value: hex('#efe6da') },
        cMid: { value: hex('#e6dccf') },
        cHor: { value: horizon.clone() },
        cLow: { value: hex('#cbbba5') },
        cGlow: { value: hex('#ffdcb2') },
      },
      vertexShader: /* glsl */`
        varying vec3 vDir;
        void main() {
          vDir = normalize(position);
          gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        }
      `,
      fragmentShader: /* glsl */`
        uniform vec3 cTop, cMid, cHor, cLow, cGlow;
        varying vec3 vDir;
        void main() {
          vec3 d = normalize(vDir);
          float h = d.y;
          vec3 col = mix(cHor, cMid, smoothstep(0.0, 0.22, h));
          col = mix(col, cTop, smoothstep(0.16, 0.72, h));
          col = mix(cLow, col, smoothstep(-0.22, 0.015, h));
          // low warm bloom toward the key light bearing
          vec3 gd = normalize(vec3(-0.62, 0.08, 0.34));
          float g = pow(max(dot(d, gd), 0.0), 2.6);
          col += cGlow * g * 0.22;
          // faint paper grain to prevent banding
          float grain = fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453);
          col += (grain - 0.5) * 0.0025;
          gl_FragColor = vec4(col, 1.0);
        }
      `,
    }),
  );
  backdrop.frustumCulled = false;
  backdrop.renderOrder = -10;
  scene.add(backdrop);

  // ground: a single shadow-receiving sweep, no props, no vegetation
  const groundGeo = new THREE.PlaneGeometry(150, 150, 1, 1);
  groundGeo.rotateX(-Math.PI / 2);
  const ground = new THREE.Mesh(groundGeo, materials.ground);
  ground.receiveShadow = true;
  ground.name = 'BackdropGround';
  scene.add(ground);

  return {
    sun, fill, hemi, ground, backdrop, sunDir, sunTarget,
    update() {},
    setPixelRatio() {},
  };
}
