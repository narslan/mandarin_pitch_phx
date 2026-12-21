defmodule MandarinPitchPhx.AnalysisRenderer do
  use Blendend.Draw
  alias Blendend.Path
  alias MandarinPitchPhx.BlendendText

  @moduledoc """
  Renders Mandarin Chinese vocal pitch contours and tone comparison
  visualizations to base64-encoded PNG images using blendend and
  semantic theme palettes aligned with Fèngmò (`xuan_paper` and `ink_stone`).
  """

  @default_width 800
  @default_height 420
  @pad_left 70
  @pad_right 90
  @pad_top 55
  @pad_bottom 50

  @semi_min -6.0
  @semi_max 6.0

  @doc """
  Renders pitch data into a base64-encoded PNG image.
  Accepts a `MandarinPitch.analyze_pitch/1` map, a list of `{time, semitone}` points, or `nil`/`[]`.
  """
  @spec render(map() | list() | nil, keyword()) :: {:ok, String.t()} | {:error, String.t()}
  def render(data \\ nil, opts \\ [])

  def render(data, opts) do
    width = Keyword.get(opts, :width, @default_width)
    height = Keyword.get(opts, :height, @default_height)
    target_tone = Keyword.get(opts, :target_tone, :all)
    show_reference = Keyword.get(opts, :show_reference, true)
    theme = Keyword.get(opts, :theme, :dark)

    semitones = extract_semitones(data)
    stats = extract_stats(data)
    colors = resolve_palette(theme)

    safe_draw(fn ->
      font_title = BlendendText.font_pair(14, latin_style: "Bold")
      font_label = BlendendText.font_pair(11, latin_style: "Regular")
      font_badge = BlendendText.font_pair(11, latin_style: "Medium")
      chart_w = width - @pad_left - @pad_right
      chart_h = height - @pad_top - @pad_bottom

      {t_min, t_max} =
        case semitones do
          [{t1, _} | _] ->
            times = Enum.map(semitones, &elem(&1, 0))
            {Enum.min(times), max(Enum.max(times), t1 + 0.3)}

          _ ->
            {0.0, 1.0}
        end

      t_range = max(t_max - t_min, 0.05)
      semi_range = @semi_max - @semi_min

      map_x = fn t -> @pad_left + (t - t_min) / t_range * chart_w end
      map_y = fn s -> @pad_top + (@semi_max - s) / semi_range * chart_h end

      draw width, height do
        clear(fill: colors.background)

        # Outer card border
        rect(2, 2, width - 4, height - 4, stroke: colors.border, stroke_width: 1.5, fill: nil)

        # Chart area background
        rect(@pad_left, @pad_top, chart_w, chart_h,
          stroke: colors.border,
          stroke_width: 1,
          fill: colors.chart_background
        )

        # Semitone horizontal grid lines and labels
        Enum.each([-6, -4, -2, 0, 2, 4, 6], fn s ->
          y = map_y.(s)
          is_zero = s == 0

          line_col = if is_zero, do: colors.zero_axis, else: colors.grid
          line_w = if is_zero, do: 1.8, else: 0.8
          line(@pad_left, y, width - @pad_right, y, stroke: line_col, stroke_width: line_w)

          st_text = if s > 0, do: "+#{s} st", else: "#{s} st"
          st_w = BlendendText.measure_width(font_label, st_text)

          BlendendText.draw_text(font_label, @pad_left - 8 - st_w, y + 4, st_text,
            fill: colors.muted
          )
        end)

        # Right axis labels: Chao 5-Level Scale
        chao_levels = [
          {4.0, "5 [高]"},
          {2.0, "4 [半高]"},
          {0.0, "3 [中]"},
          {-2.0, "2 [半低]"},
          {-4.0, "1 [低]"}
        ]

        Enum.each(chao_levels, fn {s, label} ->
          y = map_y.(s)

          BlendendText.draw_text(font_label, width - @pad_right + 8, y + 4, label,
            fill: colors.muted
          )
        end)

        # Time vertical grid lines and bottom labels
        Enum.each(0..4, fn i ->
          frac = i / 4.0
          t_val = t_min + frac * t_range
          x = @pad_left + frac * chart_w

          line(x, @pad_top, x, height - @pad_bottom,
            stroke: colors.grid,
            stroke_width: 0.7
          )

          time_str = :io_lib.format("~.2fs", [t_val]) |> to_string()
          time_w = BlendendText.measure_width(font_label, time_str)

          BlendendText.draw_text(
            font_label,
            x - time_w / 2.0,
            height - @pad_bottom + 18,
            time_str,
            fill: colors.muted
          )
        end)

        # Draw Reference Tone Curves
        if show_reference do
          draw_reference_tones(map_x, map_y, t_min, t_range, target_tone, colors, font_label)
        end

        # Draw Speaker's Pitch Contour
        if semitones != [] do
          pitch_path = Path.new!()
          [{t0, s0} | rest_pts] = semitones
          Path.move_to!(pitch_path, map_x.(t0), map_y.(s0))

          Enum.each(rest_pts, fn {t, s} ->
            clamped_s = min(max(s, @semi_min - 0.5), @semi_max + 0.5)
            Path.line_to!(pitch_path, map_x.(t), map_y.(clamped_s))
          end)

          area_path = Path.new!()
          y_zero = map_y.(0.0)
          Path.move_to!(area_path, map_x.(t0), y_zero)
          Path.line_to!(area_path, map_x.(t0), map_y.(s0))

          Enum.each(rest_pts, fn {t, s} ->
            clamped_s = min(max(s, @semi_min - 0.5), @semi_max + 0.5)
            Path.line_to!(area_path, map_x.(t), map_y.(clamped_s))
          end)

          {last_t, _} = List.last(semitones)
          Path.line_to!(area_path, map_x.(last_t), y_zero)
          Path.close!(area_path)

          fill_path(area_path, fill: colors.stroke_fill)

          stroke_path(pitch_path, stroke: colors.stroke_glow, stroke_width: 7.0)
          stroke_path(pitch_path, stroke: colors.stroke, stroke_width: 3.5)

          Enum.each(semitones, fn {t, s} ->
            clamped_s = min(max(s, @semi_min - 0.5), @semi_max + 0.5)
            x = map_x.(t)
            y = map_y.(clamped_s)

            circle(x, y, 3.5,
              fill: colors.background,
              stroke: colors.stroke,
              stroke_width: 1.5
            )
          end)

          circle(map_x.(t0), map_y.(s0), 5.5,
            fill: colors.tone2,
            stroke: colors.background,
            stroke_width: 2.0
          )

          {t_end, s_end} = List.last(semitones)

          circle(map_x.(t_end), map_y.(s_end), 5.5,
            fill: colors.tone4,
            stroke: colors.background,
            stroke_width: 2.0
          )
        else
          chart_center_x = @pad_left + chart_w / 2.0
          empty_title = "Ready for Voice Recording"
          empty_sub = "Click the microphone button to capture and visualize pitch contour"
          title_w = BlendendText.measure_width(font_badge, empty_title)
          sub_w = BlendendText.measure_width(font_label, empty_sub)

          BlendendText.draw_text(
            font_badge,
            chart_center_x - title_w / 2.0,
            div(height, 2) - 10,
            empty_title,
            fill: colors.ink
          )

          BlendendText.draw_text(
            font_label,
            chart_center_x - sub_w / 2.0,
            div(height, 2) + 16,
            empty_sub,
            fill: colors.muted
          )
        end

        BlendendText.draw_text(
          font_title,
          @pad_left,
          32,
          "Mandarin Pitch Contour (F0 Semitones)",
          fill: colors.ink
        )

        if stats && stats[:points_count] && stats[:points_count] > 0 do
          badge_text =
            "#{stats[:tone_name]} • Median: #{stats[:median_hz]} Hz • Dur: #{stats[:duration_sec]}s"

          badge_w = BlendendText.measure_width(font_badge, badge_text)

          BlendendText.draw_text(font_badge, width - 20 - badge_w, 32, badge_text,
            fill: colors.stroke
          )
        else
          if target_tone && target_tone != :all do
            badge_text = "Target Tone: Tone #{target_tone}"
            badge_w = BlendendText.measure_width(font_badge, badge_text)

            BlendendText.draw_text(font_badge, width - 20 - badge_w, 32, badge_text,
              fill: colors.stroke
            )
          end
        end
      end
      |> handle_draw_result()
    end)
  end

  # ===========================================================================
  # Reference Tone Drawing
  # ===========================================================================

  defp draw_reference_tones(map_x, map_y, t_min, t_range, target_tone, colors, font_label) do
    tones = [
      {1, colors.tone1, MandarinPitch.reference_tone(1)},
      {2, colors.tone2, MandarinPitch.reference_tone(2)},
      {3, colors.tone3, MandarinPitch.reference_tone(3)},
      {4, colors.tone4, MandarinPitch.reference_tone(4)}
    ]

    Enum.each(tones, fn {num, col, pts} ->
      is_target = target_tone == num
      show_this = target_tone == :all or is_target

      if show_this do
        path = Path.new!()
        [{r0, s0} | rest] = pts
        t0 = t_min + r0 * t_range
        Path.move_to!(path, map_x.(t0), map_y.(s0))

        Enum.each(rest, fn {r, s} ->
          t = t_min + r * t_range
          Path.line_to!(path, map_x.(t), map_y.(s))
        end)

        line_w = if is_target, do: 3.0, else: 1.5
        stroke_path(path, stroke: col, stroke_width: line_w)

        if is_target do
          {_last_r, last_s} = List.last(pts)
          tone_label = "Tone #{num}"
          tone_w = BlendendText.measure_width(font_label, tone_label)

          BlendendText.draw_text(
            font_label,
            map_x.(t_min + t_range) - tone_w - 6,
            map_y.(last_s) - 6,
            tone_label,
            fill: col
          )
        end
      end
    end)
  end

  # ===========================================================================
  # Semantic Theme Palettes (Aligned with Fèngmò: ink_stone & xuan_paper)
  # ===========================================================================

  defp resolve_palette(:dark) do
    %{
      background: rgb(38, 35, 32),
      chart_background: rgb(29, 27, 25),
      border: rgb(87, 80, 73),
      grid: rgb(63, 58, 53),
      zero_axis: rgb(56, 189, 248, 160),
      ink: rgb(245, 243, 239),
      muted: rgb(168, 162, 158),
      stroke: rgb(56, 189, 248),
      stroke_glow: rgb(56, 189, 248, 60),
      stroke_fill: rgb(56, 189, 248, 25),
      tone1: rgb(56, 189, 248, 150),
      tone2: rgb(52, 211, 153, 150),
      tone3: rgb(251, 191, 36, 160),
      tone4: rgb(244, 63, 94, 150)
    }
  end

  defp resolve_palette(_light) do
    %{
      background: rgb(250, 248, 245),
      chart_background: rgb(255, 255, 255),
      border: rgb(210, 180, 170),
      grid: rgb(235, 220, 210),
      zero_axis: rgb(2, 132, 199, 180),
      ink: rgb(45, 55, 72),
      muted: rgb(100, 116, 139),
      stroke: rgb(2, 132, 199),
      stroke_glow: rgb(2, 132, 199, 50),
      stroke_fill: rgb(2, 132, 199, 30),
      tone1: rgb(2, 132, 199, 150),
      tone2: rgb(5, 150, 105, 150),
      tone3: rgb(217, 119, 6, 160),
      tone4: rgb(225, 29, 72, 150)
    }
  end

  defp safe_draw(fun) do
    try do
      fun.()
    catch
      kind, reason ->
        formatted =
          kind
          |> Exception.format(reason, __STACKTRACE__)
          |> String.trim()

        {:error, if(formatted == "", do: inspect({kind, reason}), else: formatted)}
    end
  end

  defp handle_draw_result({:ok, base64}) when is_binary(base64), do: {:ok, base64}
  defp handle_draw_result({:error, reason}), do: {:error, inspect(reason)}
  defp handle_draw_result(other), do: {:error, "Unexpected render result: #{inspect(other)}"}

  defp extract_semitones(%{semitones: st}) when is_list(st), do: st
  defp extract_semitones(st) when is_list(st), do: st
  defp extract_semitones(_), do: []

  defp extract_stats(%{} = map), do: map
  defp extract_stats(_), do: nil
end
