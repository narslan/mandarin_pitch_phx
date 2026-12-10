// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html";
// Establish Phoenix Socket and LiveView configuration.
import { Socket } from "phoenix";
import { LiveSocket } from "phoenix_live_view";
import { hooks as colocatedHooks } from "phoenix-colocated/mandarin_pitch_phx";
import topbar from "../vendor/topbar";

const SchemeSync = {
  mounted() {
    this.syncScheme = () => {
      const attr = document.documentElement.getAttribute("data-theme");
      const currentScheme =
        attr === "light" || attr === "dark"
          ? attr
          : window.matchMedia("(prefers-color-scheme: dark)").matches
            ? "dark"
            : "light";

      this.pushEvent("scheme_changed", { scheme: currentScheme });
    };

    // Sync on initial mount
    this.syncScheme();

    // Observe changes to data-scheme on <html>
    this.observer = new MutationObserver((mutations) => {
      for (const m of mutations) {
        if (m.attributeName === "data-theme") {
          this.syncScheme();
        }
      }
    });
    this.observer.observe(document.documentElement, {
      attributes: true,
      attributeFilter: ["data-theme"],
    });

    // Also listen to system preference changes if system scheme is used
    this.mediaQuery = window.matchMedia("(prefers-color-scheme: dark)");
    this.mediaListener = () => {
      if (
        document.documentElement.getAttribute("data-theme-source") === "system"
      ) {
        this.syncScheme();
      }
    };
    this.mediaQuery.addEventListener("change", this.mediaListener);
  },

  destroyed() {
    if (this.observer) this.observer.disconnect();
    if (this.mediaQuery && this.mediaListener) {
      this.mediaQuery.removeEventListener("change", this.mediaListener);
    }
  },
};

const AudioRecorder = {
  mounted() {
    this.mediaRecorder = null;
    this.audioChunks = [];
    this.audioStream = null;
    this.analyser = null;
    this.animFrame = null;
    this.timerInterval = null;
    this.recordingStartTime = null;

    this.handleEvent("start-recording", () => this.startRecording());
    this.handleEvent("stop-recording", () => this.stopRecording());
  },

  async startRecording() {
    try {
      this.audioChunks = [];
      const stream = await navigator.mediaDevices.getUserMedia({
        audio: {
          channelCount: 1,
          sampleRate: 16000,
          echoCancellation: true,
          noiseSuppression: true,
        },
      });
      this.audioStream = stream;

      const AudioCtxClass = window.AudioContext || window.webkitAudioContext;
      this.audioCtx = new AudioCtxClass();
      const source = this.audioCtx.createMediaStreamSource(stream);
      this.analyser = this.audioCtx.createAnalyser();
      this.analyser.fftSize = 256;
      source.connect(this.analyser);

      this.startVisualizer();
      this.startTimer();

      const options = { mimeType: this.getSupportedMimeType() };
      this.mediaRecorder = new MediaRecorder(stream, options);

      this.mediaRecorder.ondataavailable = (event) => {
        if (event.data && event.data.size > 0) {
          this.audioChunks.push(event.data);
        }
      };

      this.mediaRecorder.onstop = async () => {
        this.stopVisualizer();
        this.stopTimer();

        if (this.audioStream) {
          this.audioStream.getTracks().forEach((track) => track.stop());
        }

        const mimeType = this.mediaRecorder.mimeType || "audio/webm";
        const audioBlob = new Blob(this.audioChunks, { type: mimeType });
        const audioUrl = URL.createObjectURL(audioBlob);

        try {
          const arrayBuffer = await audioBlob.arrayBuffer();
          const offlineCtx = new AudioCtxClass({ sampleRate: 16000 });
          const audioBuffer = await offlineCtx.decodeAudioData(arrayBuffer);
          const pcmFloat32 = audioBuffer.getChannelData(0);

          const uint8 = new Uint8Array(pcmFloat32.buffer);
          let binary = "";
          const len = uint8.byteLength;
          const chunkSize = 0x8000;
          for (let i = 0; i < len; i += chunkSize) {
            binary += String.fromCharCode.apply(
              null,
              uint8.subarray(i, Math.min(i + chunkSize, len)),
            );
          }
          const pcmBase64 = btoa(binary);

          this.pushEvent("audio_recorded", {
            pcm_base64: pcmBase64,
            sample_rate: audioBuffer.sampleRate,
            duration: audioBuffer.duration,
            audio_url: audioUrl,
          });
        } catch (err) {
          console.error("Audio decoding error:", err);
          this.pushEvent("audio_error", {
            message: "Failed to decode microphone audio: " + err.message,
          });
        }
      };

      this.mediaRecorder.start(100);
      this.pushEvent("recording_started", {});
    } catch (err) {
      console.error("Microphone access error:", err);
      this.pushEvent("audio_error", {
        message:
          "Microphone permission denied or not available: " + err.message,
      });
    }
  },

  stopRecording() {
    if (this.mediaRecorder && this.mediaRecorder.state !== "inactive") {
      this.mediaRecorder.stop();
    }
  },

  getSupportedMimeType() {
    const types = [
      "audio/webm;codecs=opus",
      "audio/webm",
      "audio/ogg;codecs=opus",
      "audio/ogg",
      "audio/mp4",
    ];
    for (const type of types) {
      if (MediaRecorder.isTypeSupported(type)) return type;
    }
    return "";
  },

  startTimer() {
    this.recordingStartTime = Date.now();
    const timerElem = document.getElementById("recording-timer");
    if (!timerElem) return;

    this.timerInterval = setInterval(() => {
      const elapsed = ((Date.now() - this.recordingStartTime) / 1000).toFixed(
        1,
      );
      timerElem.textContent = `${elapsed}s`;
    }, 100);
  },

  stopTimer() {
    if (this.timerInterval) {
      clearInterval(this.timerInterval);
      this.timerInterval = null;
    }
  },

  startVisualizer() {
    const canvas = document.getElementById("audio-visualizer-canvas");
    if (!canvas || !this.analyser) return;

    const ctx = canvas.getContext("2d");
    const bufferLength = this.analyser.frequencyBinCount;
    const dataArray = new Uint8Array(bufferLength);

    const draw = () => {
      this.animFrame = requestAnimationFrame(draw);
      this.analyser.getByteFrequencyData(dataArray);

      ctx.clearRect(0, 0, canvas.width, canvas.height);
      const barWidth = (canvas.width / bufferLength) * 2.5;
      let x = 0;

      for (let i = 0; i < bufferLength; i++) {
        const barHeight = (dataArray[i] / 255) * canvas.height;
        ctx.fillStyle = `rgba(56, 189, 248, ${0.4 + (dataArray[i] / 255) * 0.6})`;
        ctx.fillRect(x, canvas.height - barHeight, barWidth, barHeight);
        x += barWidth + 1;
      }
    };

    draw();
  },

  stopVisualizer() {
    if (this.animFrame) {
      cancelAnimationFrame(this.animFrame);
      this.animFrame = null;
    }
    const canvas = document.getElementById("audio-visualizer-canvas");
    if (canvas) {
      const ctx = canvas.getContext("2d");
      ctx.clearRect(0, 0, canvas.width, canvas.height);
    }
  },

  destroyed() {
    this.stopRecording();
    this.stopTimer();
    this.stopVisualizer();
  },
};
const csrfToken = document
  .querySelector("meta[name='csrf-token']")
  .getAttribute("content");
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: { _csrf_token: csrfToken },
  hooks: { ...colocatedHooks, SchemeSync, AudioRecorder },
});

// Show progress bar on live navigation and form submits
topbar.config({ barColors: { 0: "#29d" }, shadowColor: "rgba(0, 0, 0, .3)" });
window.addEventListener("phx:page-loading-start", (_info) => topbar.show(300));
window.addEventListener("phx:page-loading-stop", (_info) => topbar.hide());

// connect if there are any LiveViews on the page
liveSocket.connect();

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket;

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener(
    "phx:live_reload:attached",
    ({ detail: reloader }) => {
      // Enable server log streaming to client.
      // Disable with reloader.disableServerLogs()
      reloader.enableServerLogs();

      // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
      //
      //   * click with "c" key pressed to open at caller location
      //   * click with "d" key pressed to open at function component definition location
      let keyDown;
      window.addEventListener("keydown", (e) => (keyDown = e.key));
      window.addEventListener("keyup", (_e) => (keyDown = null));
      window.addEventListener(
        "click",
        (e) => {
          if (keyDown === "c") {
            e.preventDefault();
            e.stopImmediatePropagation();
            reloader.openEditorAtCaller(e.target);
          } else if (keyDown === "d") {
            e.preventDefault();
            e.stopImmediatePropagation();
            reloader.openEditorAtDef(e.target);
          }
        },
        true,
      );

      window.liveReloader = reloader;
    },
  );
}
