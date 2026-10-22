// ============================================================================
// AETHER NEURAL TELEMETRY & INTERACTIVE WIDGET ENGINE
// ============================================================================

document.addEventListener('DOMContentLoaded', () => {

  // 1. LIVE HIGH-FREQUENCY OSCILLOSCOPE WAVEFORM
  const telemetryCanvas = document.getElementById('telemetry-chart-canvas');
  if (telemetryCanvas) {
    const ctx = telemetryCanvas.getContext('2d');
    let width = (telemetryCanvas.width = telemetryCanvas.parentElement.clientWidth);
    let height = (telemetryCanvas.height = 160);

    window.addEventListener('resize', () => {
      if (telemetryCanvas.parentElement) {
        width = telemetryCanvas.width = telemetryCanvas.parentElement.clientWidth;
        height = telemetryCanvas.height = 160;
      }
    });

    const dataPoints = 64;
    const history = new Array(dataPoints).fill(height / 2);
    let step = 0;

    function renderWaveform() {
      step += 0.08;
      // Generate synthetic high-density neural telemetry wave
      const baseWave = Math.sin(step) * 22;
      const harmonic = Math.cos(step * 2.3) * 14;
      const jitter = (Math.random() - 0.5) * 8;
      const nextVal = height / 2 + baseWave + harmonic + jitter;

      history.shift();
      history.push(nextVal);

      ctx.clearRect(0, 0, width, height);

      // Grid Lines
      ctx.strokeStyle = 'rgba(255, 255, 255, 0.04)';
      ctx.lineWidth = 1;
      for (let y = 20; y < height; y += 35) {
        ctx.beginPath();
        ctx.moveTo(0, y);
        ctx.lineTo(width, y);
        ctx.stroke();
      }

      // Gradient Fill
      const grad = ctx.createLinearGradient(0, 0, 0, height);
      grad.addColorStop(0, 'rgba(139, 92, 246, 0.35)');
      grad.addColorStop(0.7, 'rgba(6, 182, 212, 0.1)');
      grad.addColorStop(1, 'rgba(5, 6, 8, 0)');

      // Draw Area
      ctx.beginPath();
      const sliceWidth = width / (dataPoints - 1);
      ctx.moveTo(0, height);

      for (let i = 0; i < dataPoints; i++) {
        const x = i * sliceWidth;
        const y = history[i];
        if (i === 0) ctx.lineTo(x, y);
        else {
          const prevX = (i - 1) * sliceWidth;
          const prevY = history[i - 1];
          const midX = (prevX + x) / 2;
          ctx.quadraticCurveTo(prevX, prevY, midX, (prevY + y) / 2);
        }
      }

      ctx.lineTo(width, height);
      ctx.closePath();
      ctx.fillStyle = grad;
      ctx.fill();

      // Draw Wave Stroke
      ctx.beginPath();
      for (let i = 0; i < dataPoints; i++) {
        const x = i * sliceWidth;
        const y = history[i];
        if (i === 0) ctx.moveTo(x, y);
        else {
          const prevX = (i - 1) * sliceWidth;
          const prevY = history[i - 1];
          const midX = (prevX + x) / 2;
          ctx.quadraticCurveTo(prevX, prevY, midX, (prevY + y) / 2);
        }
      }
      ctx.strokeStyle = '#a78bfa';
      ctx.lineWidth = 2.2;
      ctx.shadowColor = '#8b5cf6';
      ctx.shadowBlur = 12;
      ctx.stroke();
      ctx.shadowBlur = 0;

      // Leading beacon head
      const headX = width - 2;
      const headY = history[history.length - 1];
      ctx.beginPath();
      ctx.arc(headX, headY, 4.5, 0, Math.PI * 2);
      ctx.fillStyle = '#06b6d4';
      ctx.shadowColor = '#06b6d4';
      ctx.shadowBlur = 10;
      ctx.fill();
      ctx.shadowBlur = 0;

      requestAnimationFrame(renderWaveform);
    }

    renderWaveform();
  }

  // 2. LIVE TELEMETRY TERMINAL FEED
  const terminalLog = document.getElementById('terminal-live-feed');
  if (terminalLog) {
    const logMessages = [
      { tag: 'INGEST', text: '1.24M vector tokens streamed via gRPC endpoint `us-east-1a`' },
      { tag: 'OPTIM', text: 'Sub-quadratic cross-attention pruned: saved 34.2ms GPU latency' },
      { tag: 'SYNAPSE', text: 'Auto-rebalanced replica mesh: 12 nodes converged in 0.8ms' },
      { tag: 'ALERT', text: 'Low-confidence anomaly quarantined: 99.8% precision score' },
      { tag: 'CACHE', text: 'Zero-copy KV memory compaction achieved 4.2x throughput' },
      { tag: 'TELEMETRY', text: 'Heartbeat ping: Global p99 latency stabilized at 1.18ms' }
    ];

    let msgIndex = 0;
    setInterval(() => {
      const msg = logMessages[msgIndex % logMessages.length];
      const time = new Date().toTimeString().split(' ')[0] + '.' + Math.floor(Math.random() * 900 + 100);
      const row = document.createElement('div');
      row.className = 'font-mono text-xs flex items-center space-x-2 py-1 opacity-0 transition-opacity duration-300';
      row.innerHTML = `
        <span class="text-slate-500">[${time}]</span>
        <span class="px-1.5 py-0.5 rounded text-[10px] font-semibold ${
          msg.tag === 'ALERT' ? 'bg-amber-500/20 text-amber-300' :
          msg.tag === 'OPTIM' ? 'bg-cyan-500/20 text-cyan-300' : 'bg-violet-500/20 text-violet-300'
        }">${msg.tag}</span>
        <span class="text-slate-300 truncate">${msg.text}</span>
      `;

      terminalLog.appendChild(row);
      requestAnimationFrame(() => row.classList.remove('opacity-0'));

      if (terminalLog.children.length > 5) {
        terminalLog.removeChild(terminalLog.children[0]);
      }
      terminalLog.scrollTop = terminalLog.scrollHeight;
      msgIndex++;
    }, 2400);
  }

  // 3. INTERACTIVE ROI & CLOUD SAVINGS CALCULATOR
  const volumeSlider = document.getElementById('roi-volume-slider');
  const clustersSlider = document.getElementById('roi-clusters-slider');
  const savingsDisplay = document.getElementById('roi-savings-val');
  const latencyDisplay = document.getElementById('roi-latency-val');
  const volumeDisplay = document.getElementById('roi-volume-display');
  const clustersDisplay = document.getElementById('roi-clusters-display');

  function updateRoiCalculations() {
    if (!volumeSlider || !clustersSlider) return;
    const volMillions = parseInt(volumeSlider.value);
    const clusters = parseInt(clustersSlider.value);

    if (volumeDisplay) volumeDisplay.textContent = volMillions >= 1000 ? `${(volMillions / 1000).toFixed(1)}B events/mo` : `${volMillions}M events/mo`;
    if (clustersDisplay) clustersDisplay.textContent = `${clusters} GPU Clusters`;

    // Dynamic mathematical estimation
    const baseSavings = (volMillions * 24.5) + (clusters * 1850);
    const latencyScore = Math.max(0.8, (28 - Math.log2(clusters) * 3.5) / 12).toFixed(1);

    if (savingsDisplay) {
      savingsDisplay.textContent = `$${Math.round(baseSavings).toLocaleString()} / yr`;
    }
    if (latencyDisplay) {
      latencyDisplay.textContent = `${latencyScore} ms (99th)`;
    }
  }

  if (volumeSlider && clustersSlider) {
    volumeSlider.addEventListener('input', updateRoiCalculations);
    clustersSlider.addEventListener('input', updateRoiCalculations);
    updateRoiCalculations();
  }

  // 4. CODE SNIPPET TAB SWITCHER
  const codeSnippets = {
    typescript: `import { AetherClient } from '@aether/telemetry';

// Initialize zero-overhead streaming substrate
const aether = new AetherClient({
  endpoint: 'gateway.aether.ai/v4',
  apiKey: process.env.AETHER_API_KEY,
  telemetryMode: 'realtime-quantum'
});

// Stream petabyte-scale telemetry with autonomous drift detection
const stream = await aether.telemetry.subscribe({
  cluster: 'neural-us-east-prod',
  onAnomaly: async (anomaly) => {
    console.warn('Drift detected:', anomaly.vectorScore);
    await anomaly.autoHeal({ strategy: 'zero-downtime-reroute' });
  }
});`,
    python: `from aether import AetherTelemetry, AnomalyPolicy

# Initialize ultra-low latency client
client = AetherTelemetry(
    api_key=os.environ["AETHER_API_KEY"],
    region="global-accelerated"
)

# Ingest and predict drift vectors asynchronously
async def monitor_inference():
    async for event in client.stream_events(cluster="llm-eval-mesh"):
        if event.requires_healing():
            await event.recalibrate_weights(precision=0.994)
            print(f"Self-healed node: {event.node_id}")`,
    rust: `use aether_sdk::{AetherClient, TelemetryConfig};

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let client = AetherClient::connect(TelemetryConfig::builder()
        .cluster("neural-eu-central-1")
        .sub_millisecond_routing(true)
        .build()?).await?;

    let mut stream = client.subscribe_anomalies().await?;
    while let Some(drift) = stream.next().await {
        drift.auto_remediate().await?;
    }
    Ok(())
}`,
    curl: `curl -X POST https://api.aether.ai/v4/telemetry/stream \\
  -H "Authorization: Bearer $AETHER_API_KEY" \\
  -H "Content-Type: application/json" \\
  -d '{
    "cluster": "neural-us-east-prod",
    "resolution": "sub_millisecond",
    "auto_heal": true
  }'`
  };

  const tabButtons = document.querySelectorAll('.code-tab-btn');
  const codeDisplay = document.getElementById('code-snippet-pre');
  const copyBtn = document.getElementById('copy-code-btn');

  tabButtons.forEach(btn => {
    btn.addEventListener('click', () => {
      tabButtons.forEach(b => {
        b.classList.remove('bg-violet-600/30', 'text-violet-300', 'border-violet-500/50');
        b.classList.add('text-slate-400');
      });
      btn.classList.add('bg-violet-600/30', 'text-violet-300', 'border-violet-500/50');
      btn.classList.remove('text-slate-400');

      const lang = btn.dataset.lang;
      if (codeDisplay && codeSnippets[lang]) {
        codeDisplay.textContent = codeSnippets[lang];
      }
    });
  });

  if (copyBtn && codeDisplay) {
    copyBtn.addEventListener('click', () => {
      navigator.clipboard.writeText(codeDisplay.textContent).then(() => {
        const originalText = copyBtn.innerHTML;
        copyBtn.innerHTML = `
          <svg class="w-4 h-4 text-emerald-400" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M5 13l4 4L19 7"/>
          </svg>
          <span class="text-xs text-emerald-400">Copied!</span>
        `;
        setTimeout(() => {
          copyBtn.innerHTML = originalText;
        }, 2000);
      });
    });
  }

  // 5. REQUEST ENTERPRISE ACCESS MODAL
  const modal = document.getElementById('enterprise-modal');
  const openButtons = document.querySelectorAll('.open-access-modal');
  const closeBtn = document.getElementById('close-modal-btn');
  const modalForm = document.getElementById('access-form');
  const successState = document.getElementById('modal-success-state');

  openButtons.forEach(btn => {
    btn.addEventListener('click', (e) => {
      e.preventDefault();
      if (modal) {
        modal.classList.remove('hidden');
        document.body.style.overflow = 'hidden';
      }
    });
  });

  function closeModal() {
    if (modal) {
      modal.classList.add('hidden');
      document.body.style.overflow = '';
      if (modalForm && successState) {
        modalForm.classList.remove('hidden');
        successState.classList.add('hidden');
        modalForm.reset();
      }
    }
  }

  if (closeBtn) closeBtn.addEventListener('click', closeModal);
  if (modal) {
    modal.addEventListener('click', (e) => {
      if (e.target === modal) closeModal();
    });
  }
  window.addEventListener('keydown', (e) => {
    if (e.key === 'Escape' && modal && !modal.classList.contains('hidden')) {
      closeModal();
    }
  });

  if (modalForm && successState) {
    modalForm.addEventListener('submit', (e) => {
      e.preventDefault();
      modalForm.classList.add('hidden');
      successState.classList.remove('hidden');
    });
  }

});
