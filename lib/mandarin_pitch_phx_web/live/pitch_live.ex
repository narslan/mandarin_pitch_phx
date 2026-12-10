defmodule MandarinPitchPhxWeb.PitchLive do
  use MandarinPitchPhxWeb, :live_view

  alias MandarinPitchPhx.AnalysisRenderer

  @sample_presets [
    %{id: "you3", name: "you3 (有 • Have)", tone: 3, tone_name: "Tone 3 (上声 • 214)"},
    %{id: "yue4", name: "yue4 (月 • Moon)", tone: 4, tone_name: "Tone 4 (去声 • 51)"}
  ]

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:recording?, false)
      |> assign(:audio_url, nil)
      |> assign(:analysis, nil)
      |> assign(:chart_base64, nil)
      |> assign(:render_ms, nil)
      |> assign(:rendering?, false)
      |> assign(:target_tone, :all)
      |> assign(:show_reference, true)
      |> assign(:theme, :dark)
      |> assign(:active_sample, nil)
      |> assign(:sample_presets, @sample_presets)
      |> assign(:error, nil)
      |> allow_upload(:audio,
        accept: :any,
        max_entries: 1,
        max_file_size: 15_000_000
      )

    socket =
      if connected?(socket) do
        case AnalysisRenderer.render(nil, target_tone: :all, show_reference: true, theme: :dark) do
          {:ok, b64} -> assign(socket, :chart_base64, b64)
          _ -> socket
        end
      else
        socket
      end

    {:ok, socket}
  end

  @impl true
  def handle_event("scheme_changed", %{"scheme" => theme_str}, socket) do
    theme =
      case theme_str do
        "light" -> :light
        "dark" -> :dark
        _ -> :dark
      end

    if theme != current_theme(socket) do
      {:ok, chart_b64} =
        AnalysisRenderer.render(socket.assigns.analysis,
          target_tone: socket.assigns.target_tone,
          show_reference: socket.assigns.show_reference,
          theme: theme
        )

      socket =
        socket
        |> assign(:theme, theme)
        |> assign(:chart_base64, chart_b64)

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("start-recording", _params, socket) do
    {:noreply, push_event(socket, "start-recording", %{})}
  end

  @impl true
  def handle_event("stop-recording", _params, socket) do
    socket =
      socket
      |> assign(:recording?, false)
      |> assign(:rendering?, true)

    {:noreply, push_event(socket, "stop-recording", %{})}
  end

  @impl true
  def handle_event("recording_started", _params, socket) do
    {:noreply, assign(socket, recording?: true, error: nil)}
  end

  @impl true
  def handle_event("audio_recorded", %{"pcm_base64" => pcm_base64} = params, socket) do
    audio_url = Map.get(params, "audio_url")
    sample_rate = Map.get(params, "sample_rate", 16_000)

    start_time = System.monotonic_time()

    case Base.decode64(pcm_base64) do
      {:ok, pcm_binary} ->
        case MandarinPitch.extract_pitch(pcm_binary, sample_rate: sample_rate) do
          {:ok, points} ->
            analysis = MandarinPitch.analyze_pitch(points)

            {:ok, chart_b64} =
              AnalysisRenderer.render(analysis,
                target_tone: socket.assigns.target_tone,
                show_reference: socket.assigns.show_reference,
                theme: current_theme(socket)
              )

            elapsed_ms =
              System.monotonic_time()
              |> Kernel.-(start_time)
              |> System.convert_time_unit(:native, :millisecond)

            socket =
              socket
              |> assign(:recording?, false)
              |> assign(:rendering?, false)
              |> assign(:audio_url, audio_url)
              |> assign(:analysis, analysis)
              |> assign(:chart_base64, chart_b64)
              |> assign(:render_ms, elapsed_ms)
              |> assign(:active_sample, nil)
              |> assign(:error, nil)

            {:noreply, socket}

          {:error, reason} ->
            {:noreply,
             assign(socket,
               recording?: false,
               rendering?: false,
               error: "Pitch extraction failed: #{reason}"
             )}
        end

      :error ->
        {:noreply,
         assign(socket,
           recording?: false,
           rendering?: false,
           error: "Failed to decode audio payload from browser."
         )}
    end
  end

  @impl true
  def handle_event("audio_error", %{"message" => message}, socket) do
    {:noreply,
     assign(socket,
       recording?: false,
       rendering?: false,
       error: message
     )}
  end

  @impl true
  def handle_event("select-sample", %{"sample" => sample_id}, socket) do
    start_time = System.monotonic_time()
    sample_path = resolve_sample_path(sample_id)

    if sample_path && File.exists?(sample_path) do
      case MandarinPitch.extract_pitch_from_file(sample_path) do
        {:ok, points} ->
          analysis = MandarinPitch.analyze_pitch(points)

          preset = Enum.find(@sample_presets, &(&1.id == sample_id))
          target_tone = if preset, do: preset.tone, else: socket.assigns.target_tone

          {:ok, chart_b64} =
            AnalysisRenderer.render(analysis,
              target_tone: target_tone,
              show_reference: socket.assigns.show_reference,
              theme: current_theme(socket)
            )

          elapsed_ms =
            System.monotonic_time()
            |> Kernel.-(start_time)
            |> System.convert_time_unit(:native, :millisecond)

          socket =
            socket
            |> assign(:analysis, analysis)
            |> assign(:chart_base64, chart_b64)
            |> assign(:audio_url, "/audio/#{sample_id}.mp3")
            |> assign(:active_sample, sample_id)
            |> assign(:target_tone, target_tone)
            |> assign(:render_ms, elapsed_ms)
            |> assign(:error, nil)

          {:noreply, socket}

        {:error, reason} ->
          {:noreply, assign(socket, :error, "Failed to analyze sample #{sample_id}: #{reason}")}
      end
    else
      {:noreply, assign(socket, :error, "Sample file #{sample_id}.mp3 not found on server.")}
    end
  end

  @impl true
  def handle_event("select-target-tone", %{"tone" => tone_str}, socket) do
    target_tone =
      case tone_str do
        "all" -> :all
        t when t in ["1", "2", "3", "4"] -> String.to_integer(t)
        _ -> :all
      end

    {:ok, chart_b64} =
      AnalysisRenderer.render(socket.assigns.analysis,
        target_tone: target_tone,
        show_reference: socket.assigns.show_reference,
        theme: current_theme(socket)
      )

    socket =
      socket
      |> assign(:target_tone, target_tone)
      |> assign(:chart_base64, chart_b64)

    {:noreply, socket}
  end

  @impl true
  def handle_event("toggle-reference", _params, socket) do
    show_reference = not socket.assigns.show_reference

    {:ok, chart_b64} =
      AnalysisRenderer.render(socket.assigns.analysis,
        target_tone: socket.assigns.target_tone,
        show_reference: show_reference,
        theme: current_theme(socket)
      )

    socket =
      socket
      |> assign(:show_reference, show_reference)
      |> assign(:chart_base64, chart_b64)

    {:noreply, socket}
  end

  @impl true
  def handle_event("validate-upload", _params, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("save-upload", _params, socket) do
    start_time = System.monotonic_time()

    uploaded_files =
      consume_uploaded_entries(socket, :audio, fn %{path: path}, entry ->
        dest_dir = Path.join(System.tmp_dir!(), "cishu_pitch_uploads")
        File.mkdir_p!(dest_dir)
        dest = Path.join(dest_dir, "#{entry.uuid}_#{entry.client_name}")
        File.cp!(path, dest)
        {:ok, dest}
      end)

    case uploaded_files do
      [dest_path] ->
        case MandarinPitch.extract_pitch_from_file(dest_path) do
          {:ok, points} ->
            analysis = MandarinPitch.analyze_pitch(points)

            {:ok, chart_b64} =
              AnalysisRenderer.render(analysis,
                target_tone: socket.assigns.target_tone,
                show_reference: socket.assigns.show_reference,
                theme: current_theme(socket)
              )

            elapsed_ms =
              System.monotonic_time()
              |> Kernel.-(start_time)
              |> System.convert_time_unit(:native, :millisecond)

            File.rm(dest_path)

            socket =
              socket
              |> assign(:analysis, analysis)
              |> assign(:chart_base64, chart_b64)
              |> assign(:audio_url, nil)
              |> assign(:active_sample, nil)
              |> assign(:render_ms, elapsed_ms)
              |> assign(:error, nil)

            {:noreply, socket}

          {:error, reason} ->
            File.rm(dest_path)
            {:noreply, assign(socket, :error, "Audio analysis failed: #{reason}")}
        end

      _ ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("clear", _params, socket) do
    {:ok, empty_b64} =
      AnalysisRenderer.render(nil,
        target_tone: socket.assigns.target_tone,
        show_reference: socket.assigns.show_reference,
        theme: current_theme(socket)
      )

    socket =
      socket
      |> assign(:analysis, nil)
      |> assign(:chart_base64, empty_b64)
      |> assign(:audio_url, nil)
      |> assign(:active_sample, nil)
      |> assign(:render_ms, nil)
      |> assign(:error, nil)

    {:noreply, socket}
  end

  defp current_theme(socket), do: Map.get(socket.assigns, :theme, :dark)

  defp resolve_sample_path(sample_id) do
    priv_path =
      Path.join(["apps", "mandarin_pitch_phx", "priv", "static", "audio", "#{sample_id}.mp3"])

    if File.exists?(priv_path) do
      priv_path
    else
      mandarin_path = Path.expand("../mandarin_pitch_phx/#{sample_id}.mp3")
      if File.exists?(mandarin_path), do: mandarin_path, else: nil
    end
  end
end
