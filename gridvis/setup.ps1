Write-Host "Creating project structure..."

# Create project directories
New-Item -ItemType Directory -Force -Path "src/app" | Out-Null

# 1. package.json
$packageJson = @'
{
  "name": "torus-playground",
  "version": "0.0.0",
  "scripts": {
    "ng": "ng",
    "start": "ng serve",
    "build": "ng build",
    "watch": "ng build --watch --configuration development"
  },
  "private": true,
  "dependencies": {
    "@angular/animations": "^18.0.0",
    "@angular/common": "^18.0.0",
    "@angular/compiler": "^18.0.0",
    "@angular/core": "^18.0.0",
    "@angular/forms": "^18.0.0",
    "@angular/platform-browser": "^18.0.0",
    "@angular/platform-browser-dynamic": "^18.0.0",
    "@angular/router": "^18.0.0",
    "rxjs": "~7.8.0",
    "tslib": "^2.3.0",
    "zone.js": "~0.14.3"
  },
  "devDependencies": {
    "@angular-devkit/build-angular": "^18.0.0",
    "@angular/cli": "^18.0.0",
    "@angular/compiler-cli": "^18.0.0",
    "@types/node": "^18.18.0",
    "autoprefixer": "^10.4.19",
    "postcss": "^8.4.38",
    "tailwindcss": "^3.4.3",
    "typescript": "~5.4.2"
  }
}
'@
Set-Content -Path "package.json" -Value $packageJson -Encoding UTF8

# 2. src/main.ts
$mainTs = @'
import { bootstrapApplication } from '@angular/platform-browser';
import { App } from './app/app.component';

bootstrapApplication(App)
  .catch((err) => console.error(err));
'@
Set-Content -Path "src/main.ts" -Value $mainTs -Encoding UTF8

# 3. src/index.html
$indexHtml = @'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Torus Playground</title>
  <base href="/">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <link rel="icon" type="image/x-icon" href="favicon.ico">
</head>
<body class="bg-slate-900">
  <app-root></app-root>
</body>
</html>
'@
Set-Content -Path "src/index.html" -Value $indexHtml -Encoding UTF8

# 4. src/styles.css
$stylesCss = @'
@tailwind base;
@tailwind components;
@tailwind utilities;

/* Reset margins to ensure full screen layout works */
body, html {
  margin: 0;
  padding: 0;
  height: 100%;
  width: 100%;
}
'@
Set-Content -Path "src/styles.css" -Value $stylesCss -Encoding UTF8

# 5. src/app/app.component.ts
$appComponent = @'
import { Component, ElementRef, ViewChild, AfterViewInit, OnDestroy, signal, computed, effect, HostListener } from '@angular/core';
import { CommonModule } from '@angular/common';
import { FormsModule } from '@angular/forms';

// --- Simulation Logic ---

type SimMode = 'linear' | 'lemniscate' | 'vortex';

class TorusSim {
  // Main particle state: [theta, phi]
  state: number[] = [0, 0];
  time: number = 0;
  
  // Parameters
  mode: SimMode = 'linear';
  R: number = 2.0;       // Major radius
  r: number = 0.8;       // Minor radius
  omegaTheta: number = 2.0; 
  omegaPhi: number = 3.0;
  K: number = 0.0;       // Coupling constant

  constructor() {
    this.reset();
  }

  reset() {
    this.state = [0, 0];
    this.time = 0;
  }

  step(dt: number) {
    // Update main particle
    this.stepState(this.state, dt, 0);
    this.time += dt; // Global time increment
  }

  // Helper to step any particle state
  stepState(state: number[], dt: number, timeOffset: number, dir: number = 1, inverse: boolean = false) {
    if (this.mode === 'linear') {
      // Original Linear/Coupled Dynamics
      const theta = state[0];
      const dTheta = this.omegaTheta;
      const dPhi = this.omegaPhi + this.K * Math.sin(theta);

      state[0] += dTheta * dt * dir;
      state[1] += dPhi * dt * dir;
    } else if (this.mode === 'lemniscate') {
      // Lemniscate (Figure 8) Dynamics
      // We calculate the base position first
      const effectiveTime = (this.time * dir + timeOffset) * this.omegaTheta * 0.5;
      
      let th = Math.PI * Math.sin(effectiveTime);
      let ph = Math.PI * Math.sin(2 * effectiveTime);

      // Apply geometric inversion for Octa mode's second set
      // Rot 180 Z (Sim Y) -> phi + PI
      // Rot 180 X (Sim X) -> theta * -1, phi * -1
      // Combined: theta -> -theta, phi -> -phi + PI
      if (inverse) {
        th = -th;
        ph = -ph + Math.PI; 
      }

      state[0] = th;
      state[1] = ph;

    } else if (this.mode === 'vortex') {
      // Dual Vortex Dynamics (Drain Spiral)
      // Simulates angular momentum: spin increases as radius from Z-axis decreases
      
      // Calculate distance from center axis (radius in XZ plane)
      // Max dist = R + r (outside), Min dist = R - r (inside hole)
      const distFromAxis = this.R + this.r * Math.cos(state[0]);
      
      // Prevent division by zero extreme edge case
      const safeDist = Math.max(0.01, distFromAxis);
      
      // Velocity multiplier: 1.0 at outer edge, much higher at inner edge
      // This creates the "acceleration into the drain" effect
      const accel = (this.R + this.r) / safeDist;
      
      const dTheta = this.omegaTheta; 
      const dPhi = this.omegaPhi * accel; 

      state[0] += dTheta * dt * dir;
      state[1] += dPhi * dt * dir;
    }
  }

  get3DPosition(theta: number, phi: number): {x: number, y: number, z: number} {
    const R = this.R;
    const r = this.r;
    
    // Torus parametric equation
    const x = (R + r * Math.cos(theta)) * Math.cos(phi);
    const z = (R + r * Math.cos(theta)) * Math.sin(phi); 
    const y = r * Math.sin(theta);

    return { x, y, z: -z }; // Flip Z for RH coord system view
  }
}

// --- Component ---

type View2DMode = 'phase' | 'slice' | 'top' | 'side' | 'lemniscate';
type ParticleMode = 'single' | 'dual' | 'swarm' | 'quad' | 'octa';

interface SwarmParticle {
  state: number[]; // [theta, phi]
  offset: number;  // time offset for lemniscate
  trail: {x: number, y: number, z: number}[];
  color: string;   // template string with ALPHA
  dir?: number;    // Direction multiplier
  inverse?: boolean; // Applies the 180-deg rotation transform
}

@Component({
  selector: 'app-root',
  standalone: true,
  imports: [CommonModule, FormsModule],
  template: `
    <div class="flex flex-col h-screen bg-slate-900 text-slate-100 font-sans overflow-hidden">
      <!-- Header -->
      <header class="flex-none p-4 bg-slate-800 border-b border-slate-700 flex justify-between items-center z-10 shadow-md">
        <h1 class="text-xl font-bold bg-gradient-to-r from-cyan-400 to-blue-500 bg-clip-text text-transparent">
          Torus Playground
        </h1>
        <div class="flex gap-2">
          <button (click)="togglePlay()" class="px-4 py-1.5 rounded-full font-semibold transition-colors flex items-center gap-2"
            [ngClass]="isPlaying() ? 'bg-amber-600 hover:bg-amber-500' : 'bg-green-600 hover:bg-green-500'">
            <span *ngIf="!isPlaying()">▶ Play</span>
            <span *ngIf="isPlaying()">⏸ Pause</span>
          </button>
          <button (click)="reset()" class="px-4 py-1.5 bg-slate-700 hover:bg-slate-600 rounded-full font-semibold transition-colors">
            ↺ Reset
          </button>
        </div>
      </header>

      <!-- Main Layout -->
      <div class="flex-1 flex flex-col md:flex-row overflow-hidden relative">
        
        <!-- Controls Sidebar -->
        <aside class="w-full md:w-80 bg-slate-800/90 p-5 overflow-y-auto border-r border-slate-700 z-10 shadow-xl flex-none">
          <div class="space-y-6">

            <!-- ✨ AI Section -->
            <div class="p-4 bg-slate-700/50 rounded-lg border border-slate-600 space-y-3">
               <h3 class="text-sm font-bold text-transparent bg-clip-text bg-gradient-to-r from-purple-400 to-pink-400 flex items-center gap-2">
                 ✨ Gemini AI Lab
               </h3>
               
               <div class="space-y-2">
                 <textarea 
                    [(ngModel)]="aiPrompt" 
                    placeholder="Describe a pattern (e.g. 'Chaotic knot', 'Fast spiral', 'Fat donut')..." 
                    class="w-full bg-slate-800 text-xs text-slate-200 p-2 rounded border border-slate-600 focus:border-purple-500 focus:outline-none resize-none h-16"
                 ></textarea>
                 <div class="flex gap-2">
                   <button 
                      (click)="generatePattern()" 
                      [disabled]="isAiLoading"
                      class="flex-1 bg-purple-600 hover:bg-purple-500 disabled:bg-slate-600 text-white text-xs font-bold py-1.5 rounded transition-colors flex justify-center items-center gap-1">
                      <span *ngIf="isAiLoading" class="animate-spin">◌</span>
                      <span>Generate</span>
                   </button>
                   <button 
                      (click)="explainPattern()" 
                      [disabled]="isAiLoading"
                      class="flex-1 bg-slate-600 hover:bg-slate-500 disabled:bg-slate-700 text-white text-xs font-bold py-1.5 rounded transition-colors flex justify-center items-center gap-1">
                      <span>Explain This</span>
                   </button>
                 </div>
               </div>

               <div *ngIf="aiResponse" class="text-[11px] leading-relaxed text-slate-300 bg-slate-800 p-2 rounded border border-slate-600 animate-fadeIn">
                 {{ aiResponse }}
               </div>
               <div *ngIf="aiError" class="text-[11px] text-red-300 bg-red-900/30 p-2 rounded border border-red-800">
                 {{ aiError }}
               </div>
            </div>
            
            <!-- Mode Selection -->
            <div class="space-y-3">
               <h3 class="text-xs uppercase tracking-wider text-slate-400 font-bold border-b border-slate-700 pb-1">Movement</h3>
               
               <div class="flex flex-col gap-2">
                 <label class="text-sm text-slate-300">Physics Pattern</label>
                 <select [(ngModel)]="sim.mode" (change)="reset()" class="bg-slate-700 border border-slate-600 rounded px-2 py-1 text-sm text-white focus:outline-none focus:border-cyan-500">
                   <option value="linear">Linear / Drift</option>
                   <option value="lemniscate">Figure 8 (Lemniscate)</option>
                   <option value="vortex">Dual Vortex (Flow)</option>
                 </select>
               </div>

               <div class="flex flex-col gap-2 mt-2">
                  <label class="text-sm text-slate-300">Particle Mode</label>
                  <select [(ngModel)]="particleMode" (change)="initSwarm()" class="bg-slate-700 border border-slate-600 rounded px-2 py-1 text-sm text-white focus:outline-none focus:border-orange-500">
                    <option value="single">Single Particle</option>
                    <option value="dual">Dual (Symmetric)</option>
                    <option value="quad">Quad (Symmetric 4)</option>
                    <option value="octa">Octa (Symmetric 8)</option>
                    <option value="swarm">Swarm (Vortex)</option>
                  </select>
               </div>
            </div>

            <!-- Geometry Section -->
            <div class="space-y-3">
              <h3 class="text-xs uppercase tracking-wider text-slate-400 font-bold border-b border-slate-700 pb-1">Geometry</h3>
              
              <div class="space-y-1">
                <div class="flex justify-between text-sm">
                  <label class="text-slate-300">Major Radius (R)</label>
                  <span class="text-cyan-400 font-mono">{{sim.R | number:'1.2-2'}}</span>
                </div>
                <input type="range" min="0.5" max="4.0" step="0.1" [(ngModel)]="sim.R" class="w-full accent-cyan-500 h-1.5 bg-slate-600 rounded-lg appearance-none cursor-pointer">
              </div>

              <div class="space-y-1">
                <div class="flex justify-between text-sm">
                  <label class="text-slate-300">Minor Radius (r)</label>
                  <span class="text-cyan-400 font-mono">{{sim.r | number:'1.2-2'}}</span>
                </div>
                <input type="range" min="0.1" max="2.0" step="0.1" [(ngModel)]="sim.r" class="w-full accent-cyan-500 h-1.5 bg-slate-600 rounded-lg appearance-none cursor-pointer">
              </div>
            </div>

            <!-- Dynamics Section -->
            <div class="space-y-3">
              <h3 class="text-xs uppercase tracking-wider text-slate-400 font-bold border-b border-slate-700 pb-1">Dynamics</h3>
              
              <div class="space-y-1">
                <div class="flex justify-between text-sm">
                  <label class="text-slate-300">
                    {{ sim.mode === 'lemniscate' ? 'Speed (Freq)' : 'Theta Velocity (ωθ)' }}
                  </label>
                  <span class="text-purple-400 font-mono">{{sim.omegaTheta | number:'1.1-2'}}</span>
                </div>
                <input type="range" min="-10" max="10" step="0.1" [(ngModel)]="sim.omegaTheta" class="w-full accent-purple-500 h-1.5 bg-slate-600 rounded-lg appearance-none cursor-pointer">
              </div>

              <div class="space-y-1" [class.opacity-50]="sim.mode === 'lemniscate'" [class.pointer-events-none]="sim.mode === 'lemniscate'">
                <div class="flex justify-between text-sm">
                  <label class="text-slate-300">Phi Velocity (ω<sub>φ</sub>)</label>
                  <span class="text-pink-400 font-mono">{{sim.omegaPhi | number:'1.1-2'}}</span>
                </div>
                <input type="range" min="-10" max="10" step="0.1" [(ngModel)]="sim.omegaPhi" class="w-full accent-pink-500 h-1.5 bg-slate-600 rounded-lg appearance-none cursor-pointer">
              </div>

              <div class="space-y-1" [class.opacity-50]="sim.mode === 'lemniscate'" [class.pointer-events-none]="sim.mode === 'lemniscate'">
                <div class="flex justify-between text-sm">
                  <label class="text-slate-300">Coupling (K)</label>
                  <span class="text-yellow-400 font-mono">{{sim.K | number:'1.1-2'}}</span>
                </div>
                <input type="range" min="0" max="10" step="0.1" [(ngModel)]="sim.K" class="w-full accent-yellow-500 h-1.5 bg-slate-600 rounded-lg appearance-none cursor-pointer">
              </div>
            </div>

            <!-- View Options -->
             <div class="space-y-3">
              <h3 class="text-xs uppercase tracking-wider text-slate-400 font-bold border-b border-slate-700 pb-1">View</h3>
              <label class="flex items-center gap-2 cursor-pointer">
                <input type="checkbox" [(ngModel)]="showTrail" class="w-4 h-4 rounded border-slate-600 text-cyan-600 focus:ring-cyan-500 bg-slate-700">
                <span class="text-sm text-slate-300">Show Trail</span>
              </label>

              <div class="space-y-1 pl-6" [class.opacity-50]="!showTrail">
                 <div class="flex justify-between text-xs text-slate-400">
                    <span>Trail Length</span>
                    <span>{{trailLimit}}</span>
                 </div>
                 <input type="range" min="50" max="1500" step="50" [(ngModel)]="trailLimit" [disabled]="!showTrail" class="w-full accent-cyan-600 h-1 bg-slate-600 rounded appearance-none cursor-pointer">
              </div>

               <label class="flex items-center gap-2 cursor-pointer">
                <input type="checkbox" [(ngModel)]="autoRotate" class="w-4 h-4 rounded border-slate-600 text-cyan-600 focus:ring-cyan-500 bg-slate-700">
                <span class="text-sm text-slate-300">Auto Rotate Camera</span>
              </label>
            </div>

          </div>
        </aside>

        <!-- Visualization Area -->
        <main class="flex-1 flex flex-col min-w-0 bg-black">
          
          <!-- Top: 3D View -->
          <div class="flex-1 relative min-h-0 border-b border-slate-800">
            <canvas #mainCanvas class="block w-full h-full cursor-move touch-none"></canvas>
            
            <div class="absolute top-4 left-4 pointer-events-none z-10">
               <div class="text-xs text-slate-400 font-mono bg-black/50 p-2 rounded backdrop-blur-md">
                 <span class="text-cyan-400 font-bold">3D View</span><br>
                 Mode: <span class="text-orange-400 uppercase">{{particleMode}}</span><br>
                 <span *ngIf="particleMode !== 'swarm' && particleMode !== 'quad' && particleMode !== 'octa'">
                    θ: {{sim.state[0] % (2*Math.PI) | number:'1.2-2'}} rad<br>
                    φ: {{sim.state[1] % (2*Math.PI) | number:'1.2-2'}} rad
                 </span>
                 <span *ngIf="particleMode === 'swarm' || particleMode === 'quad' || particleMode === 'octa'">
                    Particles: {{swarm.length}}
                 </span>
               </div>
            </div>
          </div>
          
          <!-- Bottom: 2D Views -->
          <div class="h-1/3 min-h-[250px] relative bg-slate-900 border-t border-slate-700 flex-none flex flex-col">
             
             <!-- 2D Controls -->
             <div class="absolute top-2 left-2 z-10 flex gap-2">
                <select [(ngModel)]="view2DMode" (change)="draw()" class="bg-slate-800/80 text-xs text-slate-200 border border-slate-600 rounded px-2 py-1 focus:outline-none focus:border-cyan-500 cursor-pointer backdrop-blur-sm">
                  <option value="phase">Phase Space (θ vs φ)</option>
                  <option value="lemniscate">Lemniscate (Unwrapped)</option>
                  <option value="slice">Poloidal Slice (Section)</option>
                  <option value="top">Top View (X-Z)</option>
                  <option value="side">Side View (X-Y)</option>
                </select>
             </div>

             <canvas #graphCanvas class="block w-full h-full"></canvas>
          </div>

        </main>

      </div>
    </div>
  `,
  styles: [`
    :host { display: block; }
    aside::-webkit-scrollbar { width: 6px; }
    aside::-webkit-scrollbar-track { background: #1e293b; }
    aside::-webkit-scrollbar-thumb { background: #475569; border-radius: 3px; }
    aside::-webkit-scrollbar-thumb:hover { background: #64748b; }
    .animate-fadeIn { animation: fadeIn 0.3s ease-in; }
    @keyframes fadeIn { from { opacity: 0; transform: translateY(-5px); } to { opacity: 1; transform: translateY(0); } }
  `]
})
export class App implements AfterViewInit, OnDestroy {
  @ViewChild('mainCanvas') mainCanvasRef!: ElementRef<HTMLCanvasElement>;
  @ViewChild('graphCanvas') graphCanvasRef!: ElementRef<HTMLCanvasElement>;

  sim = new TorusSim();
  Math = Math; 
  
  // UI State
  isPlaying = signal(true);
  showTrail = true;
  trailLimit = 400; 
  autoRotate = false;
  view2DMode: View2DMode = 'slice';
  particleMode: ParticleMode = 'single';

  // AI State
  aiPrompt = '';
  aiResponse = '';
  aiError = '';
  isAiLoading = false;

  // Swarm Data
  swarm: SwarmParticle[] = [];

  // Animation State
  private animationId: number | null = null;
  private lastTime: number = 0;
  
  // Camera State
  private cameraAngleX = -0.5;
  private cameraAngleY = 0.5;
  private zoom = 300;
  private isDragging = false;
  private lastMouseX = 0;
  private lastMouseY = 0;

  // Trail Buffers for Single/Dual
  private trail: {x: number, y: number, z: number}[] = [];
  private trail2: {x: number, y: number, z: number}[] = [];
  private graphTrail: {x: number, y: number}[] = [];

  constructor() {}

  ngAfterViewInit() {
    this.startLoop();
    this.setupInteractions();
    this.handleResize();
    window.addEventListener('resize', this.handleResize.bind(this));
  }

  ngOnDestroy() {
    if (this.animationId !== null) {
      cancelAnimationFrame(this.animationId);
    }
    window.removeEventListener('resize', this.handleResize.bind(this));
  }

  togglePlay() {
    this.isPlaying.update(v => !v);
  }

  reset() {
    this.sim.reset();
    this.trail = [];
    this.trail2 = [];
    this.graphTrail = [];
    this.initSwarm(); // Re-init swarm on reset
  }

  // --- AI Feature Logic ---
  
  async callGemini(systemPrompt: string, userPrompt: string, isJson: boolean = false): Promise<any> {
    const apiKey = ""; // Set at runtime
    const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-09-2025:generateContent?key=${apiKey}`;
    
    const payload: any = {
      contents: [{ parts: [{ text: userPrompt }] }],
      systemInstruction: { parts: [{ text: systemPrompt }] }
    };

    if (isJson) {
      payload.generationConfig = {
        responseMimeType: "application/json",
        responseSchema: {
          type: "OBJECT",
          properties: {
             R: {type: "NUMBER"},
             r: {type: "NUMBER"},
             omegaTheta: {type: "NUMBER"},
             omegaPhi: {type: "NUMBER"},
             K: {type: "NUMBER"},
             mode: {type: "STRING", enum: ["linear", "lemniscate", "vortex"]},
             description: {type: "STRING"}
          }
        }
      };
    }

    // Retries logic
    for (let i = 3; i < 3; i++) {
        try {
            const response = await fetch(url, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify(payload)
            });
            if (!response.ok) throw new Error(response.statusText);
            const data = await response.json();
            return data;
        } catch (e) {
            if (i === 2) throw e;
            await new Promise(r => setTimeout(r, 1000 * Math.pow(2, i)));
        }
    }
  }

  async generatePattern() {
    if (!this.aiPrompt.trim()) return;
    this.isAiLoading = true;
    this.aiError = '';
    this.aiResponse = '';

    const systemPrompt = `You are a physics simulator assistant.
    The user will describe a pattern or shape for a torus simulation.
    You must return a JSON object with:
    - R (Major radius, 0.5 to 4.0)
    - r (Minor radius, 0.1 to 2.0)
    - omegaTheta (Poloidal velocity, -10 to 10)
    - omegaPhi (Toroidal velocity, -10 to 10)
    - K (Coupling constant for non-linearity, 0 to 10)
    - mode ("linear", "lemniscate", or "vortex")
    - description (A short confirmation of what you generated).
    
    If 'lemniscate' is chosen, omegaTheta controls frequency.
    For 'linear', interesting ratios of omegaTheta/omegaPhi create knots. K>0 adds chaos/warping.
    For 'vortex', it creates 4 quadrants of flow direction.`;

    try {
        const result = await this.callGemini(systemPrompt, `Generate simulation parameters for: ${this.aiPrompt}`, true);
        const text = result.candidates?.[0]?.content?.parts?.[0]?.text;
        if (text) {
            const params = JSON.parse(text);
            this.sim.R = params.R || 2;
            this.sim.r = params.r || 0.8;
            this.sim.omegaTheta = params.omegaTheta || 2;
            this.sim.omegaPhi = params.omegaPhi || 3;
            this.sim.K = params.K || 0;
            this.sim.mode = params.mode || 'linear';
            
            this.aiResponse = `✅ ${params.description}`;
            this.reset();
        }
    } catch (e) {
        this.aiError = "Failed to generate. Try again.";
        console.error(e);
    } finally {
        this.isAiLoading = false;
    }
  }

  async explainPattern() {
    this.isAiLoading = true;
    this.aiError = '';
    this.aiResponse = '';

    const systemPrompt = `You are a math and physics expert. Analyze the torus simulation parameters provided and explain the resulting pattern in 2 short sentences.
    Mention if it forms a knot, a Lissajous figure, or if it has chaotic properties (high K).
    Mention the geometry (e.g. fat torus vs thin ring).`;

    const stateDesc = `
      Mode: ${this.sim.mode}
      Major Radius R: ${this.sim.R}
      Minor Radius r: ${this.sim.r}
      Theta Velocity: ${this.sim.omegaTheta}
      Phi Velocity: ${this.sim.omegaPhi}
      Coupling K: ${this.sim.K}
    `;

    try {
        const result = await this.callGemini(systemPrompt, `Explain this simulation state:\n${stateDesc}`, false);
        const text = result.candidates?.[0]?.content?.parts?.[0]?.text;
        if (text) {
            this.aiResponse = text;
        }
    } catch (e) {
        this.aiError = "Failed to explain.";
        console.error(e);
    } finally {
        this.isAiLoading = false;
    }
  }

  // --- End AI Logic ---

  initSwarm() {
    this.swarm = [];
    this.trail = [];
    this.trail2 = [];
    this.graphTrail = [];

    if (this.particleMode === 'swarm') {
      const count = 140; // Increased count for better density with split flows
      for (let i = 0; i < count; i++) {
        const isInverse = i % 2 !== 0; // Split 50/50
        
        // Distinct colors for the two flows to visualize the symmetry
        // Normal: Cyan/Teal (160-220), Inverse: Purple/Pink (280-340)
        const hue = isInverse ? Math.random() * 60 + 280 : Math.random() * 60 + 160;

        this.swarm.push({
          state: [(Math.random() - 0.5) * 2 * Math.PI, (Math.random() - 0.5) * 2 * Math.PI],
          offset: Math.random() * 2 * Math.PI, 
          trail: [],
          color: `hsla(${hue}, 100%, 70%, ALPHA)`,
          inverse: isInverse // Apply geometric inversion (only active in Lemniscate mode)
        });
      }
    } else if (this.particleMode === 'quad' || this.particleMode === 'octa') {
      // 4 symmetric flows starting from outside equator
      const flows = [0, Math.PI/2, Math.PI, 3*Math.PI/2];
      flows.forEach((phiOffset, i) => {
          this.swarm.push({
            state: [0, phiOffset], 
            offset: phiOffset, 
            trail: [], 
            color: i % 2 === 0 ? 'rgba(34, 211, 238, ALPHA)' : 'rgba(251, 146, 60, ALPHA)',
            dir: 1
          });
      });

      // Add 4 Inverse Symmetry particles for Octa
      if (this.particleMode === 'octa') {
        // In Lemniscate mode, geometry is forced by the 'inverse' flag.
        // In Vortex/Linear, we must physically invert the start condition and velocity.
        const isLemniscate = this.sim.mode === 'lemniscate';

        flows.forEach((phiOffset, i) => {
            let startState = [0, phiOffset];
            let direction = 1;

            if (!isLemniscate) {
               // Physically invert start position: [-x, -y, z] equivalent
               // Theta -> -Theta (0 -> 0), Phi -> -Phi + PI
               startState = [0, -phiOffset + Math.PI];
               direction = -1; // Reverse time to flow backwards
            }

            this.swarm.push({
              state: startState, 
              offset: phiOffset, 
              trail: [], 
              color: i % 2 === 0 ? 'rgba(232, 121, 249, ALPHA)' : 'rgba(167, 139, 250, ALPHA)',
              dir: direction, 
              inverse: true // Used by Lemniscate stepState
            });
        });
      }
    }
  }

  private startLoop() {
    this.lastTime = performance.now();
    const loop = (time: number) => {
      const dt = Math.min((time - this.lastTime) / 1000, 0.1); 
      this.lastTime = time;

      if (this.isPlaying()) {
        this.update(dt);
      }
      this.draw();
      this.animationId = requestAnimationFrame(loop);
    };
    this.animationId = requestAnimationFrame(loop);
  }

  private update(dt: number) {
    if (this.particleMode === 'swarm' || this.particleMode === 'quad' || this.particleMode === 'octa') {
        // Update Swarm / Quad / Octa
        const swarmTrailLimit = Math.min(50, this.trailLimit / 2); 
        this.sim.time += dt; 

        for (let p of this.swarm) {
            this.sim.stepState(p.state, dt, p.offset, p.dir || 1, p.inverse || false);
            const pos = this.sim.get3DPosition(p.state[0], p.state[1]);
            p.trail.push(pos);
            while(p.trail.length > swarmTrailLimit) p.trail.shift();
        }
    } else {
        // Update Single/Dual
        this.sim.step(dt);

        // --- Particle 1 Trail ---
        const pos1 = this.sim.get3DPosition(this.sim.state[0], this.sim.state[1]);
        this.trail.push(pos1);
        while (this.trail.length > this.trailLimit) this.trail.shift();

        // --- Particle 2 Trail ---
        if (this.particleMode === 'dual') {
          const pos2 = this.sim.get3DPosition(-this.sim.state[0], -this.sim.state[1]);
          this.trail2.push(pos2);
          while (this.trail2.length > this.trailLimit) this.trail2.shift();
        } else {
          this.trail2 = [];
        }

        // --- Graph Trail (only for Single/Dual) ---
        this.graphTrail.push({ x: this.sim.state[0], y: this.sim.state[1] });
        while (this.graphTrail.length > this.trailLimit * 1.5) this.graphTrail.shift();
    }

    // Auto rotate
    if (this.autoRotate && !this.isDragging) {
      this.cameraAngleY += 0.2 * dt;
    }
  }

  private draw() {
    this.draw3D();
    this.drawBottomView();
  }

  private draw3D() {
    const canvas = this.mainCanvasRef.nativeElement;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    const w = canvas.width;
    const h = canvas.height;
    const cx = w / 2;
    const cy = h / 2;

    ctx.fillStyle = '#000000';
    ctx.fillRect(0, 0, w, h);

    const project = (x: number, y: number, z: number) => {
      let x1 = x * Math.cos(this.cameraAngleY) - z * Math.sin(this.cameraAngleY);
      let z1 = x * Math.sin(this.cameraAngleY) + z * Math.cos(this.cameraAngleY);
      let y2 = y * Math.cos(this.cameraAngleX) - z1 * Math.sin(this.cameraAngleX);
      let z2 = y * Math.sin(this.cameraAngleX) + z1 * Math.cos(this.cameraAngleX);
      const scale = this.zoom / (z2 + 10); 
      return { x: cx + x1 * scale, y: cy - y2 * scale, scale: scale, depth: z2 };
    };

    // Draw Wireframe
    ctx.lineWidth = 1;
    const numToroidal = 12;
    for (let i = 0; i < numToroidal; i++) {
      const theta = (i / numToroidal) * Math.PI * 2;
      ctx.beginPath();
      ctx.strokeStyle = `rgba(255, 255, 255, 0.1)`;
      for (let j = 0; j <= 40; j++) {
        const phi = (j / 40) * Math.PI * 2;
        const pos = this.sim.get3DPosition(theta, phi);
        const p = project(pos.x, pos.y, pos.z);
        if (j === 0) ctx.moveTo(p.x, p.y);
        else ctx.lineTo(p.x, p.y);
      }
      ctx.stroke();
    }
    const numPoloidal = 24;
    for (let i = 0; i < numPoloidal; i++) {
      const phi = (i / numPoloidal) * Math.PI * 2;
      ctx.beginPath();
      ctx.strokeStyle = `rgba(255, 255, 255, 0.05)`;
      for (let j = 0; j <= 20; j++) {
        const theta = (j / 20) * Math.PI * 2;
        const pos = this.sim.get3DPosition(theta, phi);
        const p = project(pos.x, pos.y, pos.z);
        if (j === 0) ctx.moveTo(p.x, p.y);
        else ctx.lineTo(p.x, p.y);
      }
      ctx.stroke();
    }

    const drawTrailPath = (t: {x:number, y:number, z:number}[], color: string, alphaMult: number = 1.0) => {
        if (t.length < 2) return;
        ctx.beginPath();
        for (let i = 0; i < t.length - 1; i++) {
            const p1 = project(t[i].x, t[i].y, t[i].z);
            const p2 = project(t[i+1].x, t[i+1].y, t[i+1].z);
            const alpha = (i / t.length) * alphaMult;
            ctx.strokeStyle = color.replace('ALPHA', alpha.toFixed(2));
            // Thinner lines for swarm to reduce mess
            ctx.lineWidth = (this.particleMode === 'swarm') ? 1 : 2;
            ctx.beginPath();
            ctx.moveTo(p1.x, p1.y);
            ctx.lineTo(p2.x, p2.y);
            ctx.stroke();
        }
    };

    // Draw Particle
    const drawParticle = (pos: {x:number, y:number, z:number}, color: string, glow: boolean = true) => {
        const p = project(pos.x, pos.y, pos.z);
        
        // Adjust size based on mode: smaller for swarm to reduce clutter
        // significantly reduced sizes based on feedback
        const isSmallMode = this.particleMode === 'swarm' || this.particleMode === 'quad' || this.particleMode === 'octa';
        const sizeMult = isSmallMode ? 0.08 : 0.15; // Reduced from 0.4
        const minPix = isSmallMode ? 0.8 : 1.5;
        
        const radius = Math.max(minPix, sizeMult * p.scale); 
        
        if (glow) {
            // Tighter glow
            const grad = ctx.createRadialGradient(p.x, p.y, radius * 0.2, p.x, p.y, radius * 1.2);
            grad.addColorStop(0, 'white');
            grad.addColorStop(0.4, color);
            grad.addColorStop(1, `rgba(0,0,0,0)`);
            ctx.fillStyle = grad;
        } else {
            ctx.fillStyle = color;
        }
        
        ctx.beginPath();
        ctx.arc(p.x, p.y, radius, 0, Math.PI * 2);
        ctx.fill();
    };

    if (this.particleMode === 'swarm' || this.particleMode === 'quad' || this.particleMode === 'octa') {
        // Draw Swarm
        for (let p of this.swarm) {
             const pos = this.sim.get3DPosition(p.state[0], p.state[1]);
             if (this.showTrail) {
                 drawTrailPath(p.trail, p.color, 0.6);
             }
             drawParticle(pos, p.color.replace('ALPHA', '1'), this.particleMode !== 'swarm');
        }
    } else {
        // Single / Dual
        if (this.showTrail) {
            drawTrailPath(this.trail, `rgba(0, 255, 255, ALPHA)`); 
            if (this.particleMode === 'dual') {
                drawTrailPath(this.trail2, `rgba(255, 165, 0, ALPHA)`); 
            }
        }

        const pos1 = this.sim.get3DPosition(this.sim.state[0], this.sim.state[1]);
        drawParticle(pos1, 'cyan', true);

        if (this.particleMode === 'dual') {
            const pos2 = this.sim.get3DPosition(-this.sim.state[0], -this.sim.state[1]);
            drawParticle(pos2, 'orange', true);
        }
    }
  }

  private drawBottomView() {
    const canvas = this.graphCanvasRef.nativeElement;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    
    // Clear
    ctx.fillStyle = 'rgba(15, 23, 42, 1)';
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    if (this.view2DMode === 'phase') {
      this.drawPhaseSpace(ctx, canvas.width, canvas.height);
    } else if (this.view2DMode === 'lemniscate') {
      this.drawLemniscateView(ctx, canvas.width, canvas.height);
    } else {
      this.drawGeometricSlice(ctx, canvas.width, canvas.height);
    }
  }

  private drawPhaseSpace(ctx: CanvasRenderingContext2D, w: number, h: number) {
    // Grid
    ctx.strokeStyle = '#334155';
    ctx.lineWidth = 1;
    ctx.beginPath();
    const scaleX = w / (Math.PI * 2);
    const scaleY = h / (Math.PI * 2);
    
    for(let i=0; i<=4; i++) {
      const val = i * Math.PI / 2;
      const x = (val % (Math.PI*2)) * scaleX;
      const y = h - (val % (Math.PI*2)) * scaleY;
      ctx.moveTo(x, 0); ctx.lineTo(x, h);
      ctx.moveTo(0, y); ctx.lineTo(w, y);
    }
    ctx.stroke();

    const drawDot = (th: number, ph: number, color: string) => {
        let tx = th % (Math.PI * 2);
        let ty = ph % (Math.PI * 2);
        if (tx < 0) tx += Math.PI * 2;
        if (ty < 0) ty += Math.PI * 2;
        ctx.fillStyle = color;
        ctx.beginPath();
        ctx.arc(tx * scaleX, h - (ty * scaleY), 2, 0, Math.PI * 2);
        ctx.fill();
    };

    if (this.particleMode === 'swarm' || this.particleMode === 'quad' || this.particleMode === 'octa') {
        for (let p of this.swarm) {
            drawDot(p.state[0], p.state[1], p.color.replace('ALPHA', '1'));
        }
    } else {
        // P1
        ctx.fillStyle = 'rgba(100, 210, 255, 0.6)';
        for (let point of this.graphTrail) {
          let th = point.x % (Math.PI * 2);
          let ph = point.y % (Math.PI * 2);
          if (th < 0) th += Math.PI * 2;
          if (ph < 0) ph += Math.PI * 2;
          ctx.fillRect(th * scaleX, h - (ph * scaleY), 2, 2);
        }
        drawDot(this.sim.state[0], this.sim.state[1], '#fff');
        
        if (this.particleMode === 'dual') {
            drawDot(-this.sim.state[0], -this.sim.state[1], 'orange');
        }
    }

    ctx.fillStyle = '#94a3b8';
    ctx.font = '10px monospace';
    ctx.fillText('θ', w - 10, h - 5);
    ctx.fillText('φ', 5, 10);
  }

  private drawLemniscateView(ctx: CanvasRenderingContext2D, w: number, h: number) {
    const cx = w / 2;
    const cy = h / 2;
    // Fit range [-PI, PI] comfortably
    const scale = Math.min(w, h) / (2.5 * Math.PI);

    // Axes
    ctx.strokeStyle = '#475569';
    ctx.lineWidth = 1;
    ctx.beginPath();
    ctx.moveTo(0, cy); ctx.lineTo(w, cy);
    ctx.moveTo(cx, 0); ctx.lineTo(cx, h);
    ctx.stroke();

    // Box [-PI, PI] visual guide
    ctx.strokeStyle = '#1e293b';
    ctx.strokeRect(cx - Math.PI*scale, cy - Math.PI*scale, 2*Math.PI*scale, 2*Math.PI*scale);

    // Helper to map coordinate to view
    const getDrawPos = (th: number, ph: number) => {
        let drawTh = th;
        let drawPh = ph;

        if (this.sim.mode === 'linear' || this.sim.mode === 'vortex') {
            // Wrap to [-PI, PI]
            drawTh = th - 2 * Math.PI * Math.round(th / (2 * Math.PI));
            drawPh = ph - 2 * Math.PI * Math.round(ph / (2 * Math.PI));
        }

        return {
            x: cx + drawTh * scale,
            y: cy - drawPh * scale
        };
    };

    const drawDot = (th: number, ph: number, color: string) => {
        const pos = getDrawPos(th, ph);
        ctx.fillStyle = color;
        ctx.beginPath();
        ctx.arc(pos.x, pos.y, 2, 0, Math.PI * 2);
        ctx.fill();
    };

    // Draw Swarm/Quad Dots (Trails omitted for performance in this complex view)
    if (this.particleMode === 'swarm' || this.particleMode === 'quad' || this.particleMode === 'octa') {
        for (let p of this.swarm) {
            drawDot(p.state[0], p.state[1], p.color.replace('ALPHA', '1'));
        }
    } else {
        // Draw Trail for Single/Dual
        if (this.graphTrail.length > 1) {
            ctx.beginPath();
            let started = false;
            
            for (let i = 0; i < this.graphTrail.length - 1; i++) {
                const p1 = this.graphTrail[i];
                const p2 = this.graphTrail[i+1];
                
                const pos1 = getDrawPos(p1.x, p1.y);
                const pos2 = getDrawPos(p2.x, p2.y);
                
                // If wrapping happens (distance too large), break the line
                // Increase tolerance slightly for high speed, but keep low enough to catch wraps
                const distSq = (pos1.x - pos2.x)**2 + (pos1.y - pos2.y)**2;
                if (distSq > 2000) { 
                    ctx.stroke();
                    ctx.beginPath();
                    started = false;
                    continue; 
                }

                if (!started) {
                    ctx.moveTo(pos1.x, pos1.y);
                    started = true;
                }
                ctx.lineTo(pos2.x, pos2.y);
            }
            ctx.strokeStyle = 'rgba(100, 210, 255, 0.5)';
            ctx.stroke();
        }

        drawDot(this.sim.state[0], this.sim.state[1], '#fff');
        
        if (this.particleMode === 'dual') {
            drawDot(-this.sim.state[0], -this.sim.state[1], 'orange');
        }
    }
    
    // Labels
    ctx.fillStyle = '#94a3b8';
    ctx.font = '10px monospace';
    const labelSuffix = (this.sim.mode === 'linear' || this.sim.mode === 'vortex') ? '(wrapped)' : '(raw)';
    ctx.fillText(`θ ${labelSuffix}`, w - 70, cy - 5);
    ctx.fillText(`φ ${labelSuffix}`, cx + 5, 10);
  }

  private drawGeometricSlice(ctx: CanvasRenderingContext2D, w: number, h: number) {
     const cx = w / 2;
     const cy = h / 2;
     
     const maxDim = this.sim.R + this.sim.r;
     const scale = Math.min(w, h) / (2.2 * maxDim); 

     // --- Draw Reference Geometry ---
     ctx.strokeStyle = '#334155';
     ctx.lineWidth = 1;

     if (this.view2DMode === 'top') {
        ctx.beginPath();
        ctx.arc(cx, cy, (this.sim.R + this.sim.r) * scale, 0, Math.PI * 2);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(cx, cy, Math.max(0, this.sim.R - this.sim.r) * scale, 0, Math.PI * 2);
        ctx.stroke();
     } else if (this.view2DMode === 'side') {
        const rPx = this.sim.r * scale;
        const RrPx = (this.sim.R + this.sim.r) * scale;
        ctx.beginPath();
        ctx.moveTo(0, cy - rPx); ctx.lineTo(w, cy - rPx);
        ctx.moveTo(0, cy + rPx); ctx.lineTo(w, cy + rPx);
        ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(cx - RrPx, 0); ctx.lineTo(cx - RrPx, h);
        ctx.moveTo(cx + RrPx, 0); ctx.lineTo(cx + RrPx, h);
        ctx.stroke();
     } else if (this.view2DMode === 'slice') {
        ctx.strokeStyle = '#475569';
        ctx.beginPath();
        ctx.moveTo(cx - this.sim.R * scale, 0); 
        ctx.lineTo(cx - this.sim.R * scale, h);
        ctx.stroke();
        ctx.strokeStyle = '#64748b';
        ctx.beginPath();
        ctx.arc(cx, cy, this.sim.r * scale, 0, Math.PI * 2);
        ctx.stroke();
     }

     const drawProjTrail = (t: {x:number, y:number, z:number}[], color: string) => {
        if (t.length < 2) return;
        
        // We draw segment by segment to handle alpha and jumps
        for(let i=0; i<t.length-1; i++) {
           let x1, y1, x2, y2;
           if (this.view2DMode === 'top') {
               x1 = cx + t[i].x * scale;
               y1 = cy - t[i].z * scale;
               x2 = cx + t[i+1].x * scale;
               y2 = cy - t[i+1].z * scale;
           } else if (this.view2DMode === 'side') {
               x1 = cx + t[i].x * scale;
               y1 = cy - t[i].y * scale;
               x2 = cx + t[i+1].x * scale;
               y2 = cy - t[i+1].y * scale;
           } else {
               // Slice
               const rho1 = Math.sqrt(t[i].x**2 + t[i].z**2);
               const rho2 = Math.sqrt(t[i+1].x**2 + t[i+1].z**2);
               x1 = cx + (rho1 - this.sim.R) * scale;
               y1 = cy - t[i].y * scale;
               x2 = cx + (rho2 - this.sim.R) * scale;
               y2 = cy - t[i+1].y * scale;
           }

           // Distance check for discontinuity (respawn or wrap)
           const distSq = (x1 - x2)**2 + (y1 - y2)**2;
           if (distSq > 2000) continue; // Skip this segment if too long

           const alpha = i / t.length;
           ctx.strokeStyle = color.replace('ALPHA', alpha.toString());
           ctx.lineWidth = 1;
           ctx.beginPath();
           ctx.moveTo(x1, y1);
           ctx.lineTo(x2, y2);
           ctx.stroke();
        }
     };

     // Draw trails
     if (this.showTrail) {
        if (this.particleMode === 'swarm' || this.particleMode === 'quad' || this.particleMode === 'octa') {
             for (let p of this.swarm) {
                 drawProjTrail(p.trail, p.color);
             }
        } else {
             drawProjTrail(this.trail, `rgba(0, 255, 255, ALPHA)`);
             if (this.particleMode === 'dual') drawProjTrail(this.trail2, `rgba(255, 165, 0, ALPHA)`);
        }
     }

     const drawProjDot = (pos: {x:number, y:number, z:number}, color: string) => {
        let px, py;
        if (this.view2DMode === 'top') {
            px = cx + pos.x * scale;
            py = cy - pos.z * scale;
        } else if (this.view2DMode === 'side') {
            px = cx + pos.x * scale;
            py = cy - pos.y * scale;
        } else {
            const rho = Math.sqrt(pos.x**2 + pos.z**2);
            px = cx + (rho - this.sim.R) * scale;
            py = cy - pos.y * scale;
        }
        ctx.fillStyle = color;
        ctx.beginPath();
        ctx.arc(px, py, 2, 0, Math.PI*2);
        ctx.fill();
     };

    if (this.particleMode === 'swarm' || this.particleMode === 'quad' || this.particleMode === 'octa') {
        for (let p of this.swarm) {
             const pos = this.sim.get3DPosition(p.state[0], p.state[1]);
             drawProjDot(pos, p.color.replace('ALPHA', '1'));
        }
    } else {
         const p1 = this.sim.get3DPosition(this.sim.state[0], this.sim.state[1]);
         drawProjDot(p1, 'cyan');
         
         if (this.particleMode === 'dual') {
            const p2 = this.sim.get3DPosition(-this.sim.state[0], -this.sim.state[1]);
            drawProjDot(p2, 'orange');
         }
    }
  }

  // --- Interaction & Events ---

  private handleResize() {
    if (this.mainCanvasRef) {
      const parent = this.mainCanvasRef.nativeElement.parentElement;
      if (parent) {
        this.mainCanvasRef.nativeElement.width = parent.clientWidth;
        this.mainCanvasRef.nativeElement.height = parent.clientHeight;
      }
    }
    if (this.graphCanvasRef) {
      const parent = this.graphCanvasRef.nativeElement.parentElement;
      if (parent) {
        this.graphCanvasRef.nativeElement.width = parent.clientWidth;
        this.graphCanvasRef.nativeElement.height = parent.clientHeight;
      }
    }
    this.draw();
  }

  setupInteractions() {
    const canvas = this.mainCanvasRef.nativeElement;
    
    const onMove = (e: MouseEvent | TouchEvent) => {
      if (!this.isDragging) return;
      e.preventDefault();
      const clientX = 'touches' in e ? e.touches[0].clientX : (e as MouseEvent).clientX;
      const clientY = 'touches' in e ? e.touches[0].clientY : (e as MouseEvent).clientY;
      const deltaX = clientX - this.lastMouseX;
      const deltaY = clientY - this.lastMouseY;
      this.cameraAngleY += deltaX * 0.01;
      this.cameraAngleX += deltaY * 0.01;
      this.cameraAngleX = Math.max(-Math.PI/2, Math.min(Math.PI/2, this.cameraAngleX));
      this.lastMouseX = clientX;
      this.lastMouseY = clientY;
    };

    const onStart = (e: MouseEvent | TouchEvent) => {
      this.isDragging = true;
      this.lastMouseX = 'touches' in e ? e.touches[0].clientX : (e as MouseEvent).clientX;
      this.lastMouseY = 'touches' in e ? e.touches[0].clientY : (e as MouseEvent).clientY;
    };

    const onEnd = () => { this.isDragging = false; };

    canvas.addEventListener('mousedown', onStart);
    canvas.addEventListener('mousemove', onMove);
    window.addEventListener('mouseup', onEnd);
    canvas.addEventListener('touchstart', onStart, {passive: false});
    canvas.addEventListener('touchmove', onMove, {passive: false});
    window.addEventListener('touchend', onEnd);
    canvas.addEventListener('wheel', (e) => {
      e.preventDefault();
      this.zoom += e.deltaY * -0.5;
      this.zoom = Math.max(50, Math.min(1000, this.zoom));
    }, {passive: false});
  }
}
'@
Set-Content -Path "src/app/app.component.ts" -Value $appComponent -Encoding UTF8

# 6. angular.json
$angularJson = @'
{
  "$schema": "./node_modules/@angular/cli/lib/config/schema.json",
  "version": 1,
  "newProjectRoot": "projects",
  "projects": {
    "torus-playground": {
      "projectType": "application",
      "schematics": {},
      "root": "",
      "sourceRoot": "src",
      "prefix": "app",
      "architect": {
        "build": {
          "builder": "@angular-devkit/build-angular:browser",
          "options": {
            "outputPath": "dist/torus-playground",
            "index": "src/index.html",
            "main": "src/main.ts",
            "polyfills": [
              "zone.js"
            ],
            "tsConfig": "tsconfig.app.json",
            "assets": [
              "src/favicon.ico",
              "src/assets"
            ],
            "styles": [
              "src/styles.css"
            ],
            "scripts": []
          },
          "configurations": {
            "production": {
              "budgets": [
                {
                  "type": "initial",
                  "maximumWarning": "500kb",
                  "maximumError": "1mb"
                },
                {
                  "type": "anyComponentStyle",
                  "maximumWarning": "2kb",
                  "maximumError": "4kb"
                }
              ],
              "outputHashing": "all"
            },
            "development": {
              "optimization": false,
              "extractLicenses": false,
              "sourceMap": true
            }
          },
          "defaultConfiguration": "production"
        },
        "serve": {
          "builder": "@angular-devkit/build-angular:dev-server",
          "configurations": {
            "production": {
              "buildTarget": "torus-playground:build:production"
            },
            "development": {
              "buildTarget": "torus-playground:build:development"
            }
          },
          "defaultConfiguration": "development"
        }
      }
    }
  }
}
'@
Set-Content -Path "angular.json" -Value $angularJson -Encoding UTF8

# 7. tsconfig.json
$tsconfigJson = @'
{
  "compileOnSave": false,
  "compilerOptions": {
    "baseUrl": "./",
    "outDir": "./dist/out-tsc",
    "forceConsistentCasingInFileNames": true,
    "strict": true,
    "noImplicitOverride": true,
    "noPropertyAccessFromIndexSignature": true,
    "noImplicitReturns": true,
    "noFallthroughCasesInSwitch": true,
    "sourceMap": true,
    "declaration": false,
    "downlevelIteration": true,
    "experimentalDecorators": true,
    "moduleResolution": "node",
    "importHelpers": true,
    "target": "ES2022",
    "module": "ES2022",
    "useDefineForClassFields": false,
    "lib": [
      "ES2022",
      "dom"
    ]
  },
  "angularCompilerOptions": {
    "enableI18nLegacyMessageIdFormat": false,
    "strictInjectionParameters": true,
    "strictInputAccessModifiers": true,
    "strictTemplates": true
  }
}
'@
Set-Content -Path "tsconfig.json" -Value $tsconfigJson -Encoding UTF8

# 8. tsconfig.app.json
$tsconfigAppJson = @'
{
  "extends": "./tsconfig.json",
  "compilerOptions": {
    "outDir": "./dist/out-tsc/app",
    "types": []
  },
  "files": [
    "src/main.ts"
  ],
  "include": [
    "src/**/*.d.ts"
  ]
}
'@
Set-Content -Path "tsconfig.app.json" -Value $tsconfigAppJson -Encoding UTF8

# 9. tailwind.config.js
$tailwindConfig = @'
/** @type {import('tailwindcss').Config} */
module.exports = {
  content: [
    "./src/**/*.{html,ts}",
  ],
  theme: {
    extend: {},
  },
  plugins: [],
}
'@
Set-Content -Path "tailwind.config.js" -Value $tailwindConfig -Encoding UTF8

# 10. Dockerfile
$dockerfile = @'
# Stage 1: Build the Angular app
FROM node:20-alpine AS build

WORKDIR /app

# Copy package.json and install dependencies
COPY package.json ./
RUN npm install

# Copy the rest of the app and build
COPY . .
RUN npm run build

# Stage 2: Serve via Nginx
FROM nginx:alpine

# Copy the build output to Nginx HTML folder
COPY --from=build /app/dist/torus-playground/browser /usr/share/nginx/html
# Note: if using older Angular builder, path might be /app/dist/torus-playground

COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80
'@
Set-Content -Path "Dockerfile" -Value $dockerfile -Encoding UTF8

# 11. nginx.conf
$nginxConf = @'
server {
    listen 80;
    server_name localhost;
    root /usr/share/nginx/html;
    index index.html;

    location / {
        try_files $uri $uri/ /index.html;
    }

    # Optional: Cache control for static assets
    location ~* \.(js|css|png|jpg|jpeg|gif|ico|svg)$ {
        expires 1y;
        add_header Cache-Control "public, no-transform";
    }
}
'@
Set-Content -Path "nginx.conf" -Value $nginxConf -Encoding UTF8

Write-Host "Project structure created successfully!"