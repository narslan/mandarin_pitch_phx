defmodule MandarinPitchPhx.AnalysisRenderer do
  use Blendend.Draw
  alias Blendend.Path
  alias MandarinPitchPhx.BlendendText

  @moduledoc """
  Renders Mandarin Chinese vocal pitch contours and tone comparison
  visualizations to base64-encoded PNG images using blendend.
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

    font_title = BlendendText.font_pair(14, latin_style: "Bold")
    font_label = BlendendText.font_pair(11, latin_style: "Regular")
    font_badge = BlendendText.font_pair(11, latin_style: "Medium")
    chart_w = width - @pad_left - @pad_right
    chart_h = height - @pad_top - @pad_bottom

    # Calculate time domain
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

    # Color palette based on theme
    colors = theme_colors(theme)

    try do
      result =
        draw width, height do
          clear(fill: colors.bg)

          # Outer card border
          rect(2, 2, width - 4, height - 4, stroke: colors.border, stroke_width: 1.5, fill: nil)

          # Chart area background
          rect(@pad_left, @pad_top, chart_w, chart_h,
            stroke: colors.grid_border,
            stroke_width: 1,
            fill: colors.chart_bg
          )

          # Semitone horizontal grid lines and labels
          Enum.each([-6, -4, -2, 0, 2, 4, 6], fn s ->
            y = map_y.(s)
            is_zero = s == 0

            line_col = if is_zero, do: colors.zero_axis, else: colors.grid_line
            line_w = if is_zero, do: 1.8, else: 0.8
            line(@pad_left, y, width - @pad_right, y, stroke: line_col, stroke_width: line_w)

            # Left axis label: Semitones (right-aligned, explicit fill)
            st_text = if s > 0, do: "+#{s} st", else: "#{s} st"
            st_w = BlendendText.measure_width(font_label, st_text)

            BlendendText.draw_text(font_label, @pad_left - 8 - st_w, y + 4, st_text,
              fill: colors.text_muted
            )
          end)

          # Right axis labels: Chao 5-Level Scale (explicit fill)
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
              fill: colors.text_muted
            )
          end)

          # Time vertical grid lines and bottom labels (5 intervals)
          Enum.each(0..4, fn i ->
            frac = i / 4.0
            t_val = t_min + frac * t_range
            x = @pad_left + frac * chart_w

            line(x, @pad_top, x, height - @pad_bottom,
              stroke: colors.grid_line,
              stroke_width: 0.7
            )

            time_str = :io_lib.format("~.2fs", [t_val]) |> to_string()
            time_w = BlendendText.measure_width(font_label, time_str)

            BlendendText.draw_text(
              font_label,
              x - time_w / 2.0,
              height - @pad_bottom + 18,
              time_str,
              fill: colors.text_muted
            )
          end)

          # Draw Reference Tone Curves
          if show_reference do
            draw_reference_tones(map_x, map_y, t_min, t_range, target_tone, colors, font_label)
          end

          # Draw Speaker's Pitch Contour
          if semitones != [] do
            # Build pitch path
            pitch_path = Path.new!()
            [{t0, s0} | rest_pts] = semitones
            Path.move_to!(pitch_path, map_x.(t0), map_y.(s0))

            Enum.each(rest_pts, fn {t, s} ->
              # Clamp within display bounds
              clamped_s = min(max(s, @semi_min - 0.5), @semi_max + 0.5)
              Path.line_to!(pitch_path, map_x.(t), map_y.(clamped_s))
            end)

            # Area under curve (soft glow fill)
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

            fill_path(area_path, fill: colors.curve_fill)

            # Outer glow and main contour stroke
            stroke_path(pitch_path, stroke: colors.curve_glow, stroke_width: 7.0)
            stroke_path(pitch_path, stroke: colors.curve_main, stroke_width: 3.5)

            # Data point pearls along curve
            Enum.each(semitones, fn {t, s} ->
              clamped_s = min(max(s, @semi_min - 0.5), @semi_max + 0.5)
              x = map_x.(t)
              y = map_y.(clamped_s)

              circle(x, y, 3.5,
                fill: colors.point_fill,
                stroke: colors.curve_main,
                stroke_width: 1.5
              )
            end)

            # Start point (Green)
            circle(map_x.(t0), map_y.(s0), 5.5,
              fill: rgb(16, 185, 129),
              stroke: rgb(255, 255, 255),
              stroke_width: 2.0
            )

            # End point (Rose)
            {t_end, s_end} = List.last(semitones)

            circle(map_x.(t_end), map_y.(s_end), 5.5,
              fill: rgb(244, 63, 94),
              stroke: rgb(255, 255, 255),
              stroke_width: 2.0
            )
          else
            # Empty state watermark text (centered inside chart area)
            chart_center_x = @pad_left + chart_w / 2.0
            empty_title = "Ready for Voice Recording"
            empty_sub = "Click 'Start Recording' to capture and visualize pitch contour"
            title_w = BlendendText.measure_width(font_badge, empty_title)
            sub_w = BlendendText.measure_width(font_label, empty_sub)

            BlendendText.draw_text(
              font_badge,
              chart_center_x - title_w / 2.0,
              div(height, 2) - 10,
              empty_title,
              fill: colors.watermark_title
            )

            BlendendText.draw_text(
              font_label,
              chart_center_x - sub_w / 2.0,
              div(height, 2) + 16,
              empty_sub,
              fill: colors.watermark_sub
            )
          end

          # Top Chart Title and Legend (explicit fill)
          BlendendText.draw_text(
            font_title,
            @pad_left,
            32,
            "Mandarin Pitch Contour (F0 Semitones)",
            fill: colors.text_title
          )

          # Top Stats Badges (right-aligned, explicit fill)
          if stats && stats[:points_count] && stats[:points_count] > 0 do
            badge_text =
              "#{stats[:tone_name]} • Median: #{stats[:median_hz]} Hz • Dur: #{stats[:duration_sec]}s"

            badge_w = BlendendText.measure_width(font_badge, badge_text)

            BlendendText.draw_text(font_badge, width - 20 - badge_w, 32, badge_text,
              fill: colors.text_badge
            )
          else
            if target_tone && target_tone != :all do
              badge_text = "Target Tone: Tone #{target_tone}"
              badge_w = BlendendText.measure_width(font_badge, badge_text)

              BlendendText.draw_text(font_badge, width - 20 - badge_w, 32, badge_text,
                fill: colors.text_badge
              )
            end
          end
        end

      case result do
        {:ok, base64} when is_binary(base64) -> {:ok, base64}
        {:error, reason} -> {:error, inspect(reason)}
        other -> {:error, "Unexpected render result: #{inspect(other)}"}
      end
    rescue
      e -> {:error, Exception.format(:error, e, __STACKTRACE__)}
    catch
      kind, reason -> {:error, Exception.format(kind, reason, __STACKTRACE__)}
    end
  end

  # ===========================================================================
  # Reference Tone Drawing
  # ===========================================================================

  defp draw_reference_tones(map_x, map_y, t_min, t_range, target_tone, colors, font_label) do
    tones = [
      {1, "Tone 1 (55)", colors.tone1, MandarinPitch.reference_tone(1)},
      {2, "Tone 2 (35)", colors.tone2, MandarinPitch.reference_tone(2)},
      {3, "Tone 3 (214)", colors.tone3, MandarinPitch.reference_tone(3)},
      {4, "Tone 4 (51)", colors.tone4, MandarinPitch.reference_tone(4)}
    ]

    Enum.each(tones, fn {num, _name, col, pts} ->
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

        # Label tone at right end of guide curve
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
  # Theme Color Palettes
  # ===========================================================================

  defp theme_colors(:dark) do
    %{
      # slate-900
      bg: rgb(15, 23, 42),
      # slate-800
      border: rgb(30, 41, 59),
      # slate-950
      chart_bg: rgb(2, 6, 23, 220),
      # slate-700
      grid_border: rgb(51, 65, 85),
      # slate-600
      grid_line: rgb(71, 85, 105, 90),
      # sky-400 axis
      zero_axis: rgb(56, 189, 248, 160),
      # sky-400 vivid
      curve_main: rgb(56, 189, 248),
      # glowing halo
      curve_glow: rgb(56, 189, 248, 60),
      # soft area fill
      curve_fill: rgb(56, 189, 248, 25),
      point_fill: rgb(240, 249, 255),
      # Text colors (light text for dark background)
      # slate-50
      text_title: rgb(248, 250, 252),
      # slate-300
      text_label: rgb(203, 213, 225),
      # slate-400
      text_muted: rgb(148, 163, 184),
      # sky-400
      text_badge: rgb(56, 189, 248),
      # slate-300
      watermark_title: rgb(203, 213, 225),
      # slate-400
      watermark_sub: rgb(148, 163, 184),
      # Reference tones
      # Tone 1 Blue
      tone1: rgb(56, 189, 248, 130),
      # Tone 2 Green
      tone2: rgb(52, 211, 153, 130),
      # Tone 3 Amber
      tone3: rgb(251, 191, 36, 140),
      # Tone 4 Rose
      tone4: rgb(244, 63, 94, 130)
    }
  end

  defp theme_colors(:light) do
    %{
      # warm rice paper
      bg: rgb(250, 248, 245),
      # slate-200
      border: rgb(226, 232, 240),
      # white
      chart_bg: rgb(255, 255, 255, 240),
      # slate-300
      grid_border: rgb(203, 213, 225),
      # slate-200
      grid_line: rgb(226, 232, 240, 160),
      # sky-600
      zero_axis: rgb(2, 132, 199, 180),
      # sky-600
      curve_main: rgb(2, 132, 199),
      curve_glow: rgb(2, 132, 199, 50),
      curve_fill: rgb(2, 132, 199, 30),
      point_fill: rgb(255, 255, 255),
      # Text colors (dark text for light background)
      # slate-900
      text_title: rgb(15, 23, 42),
      # slate-700
      text_label: rgb(51, 65, 85),
      # slate-500
      text_muted: rgb(100, 116, 139),
      # sky-600
      text_badge: rgb(2, 132, 199),
      # slate-600
      watermark_title: rgb(71, 85, 105),
      # slate-400
      watermark_sub: rgb(148, 163, 184),
      # Reference tones
      tone1: rgb(2, 132, 199, 130),
      tone2: rgb(5, 150, 105, 130),
      tone3: rgb(217, 119, 6, 140),
      tone4: rgb(225, 29, 72, 130)
    }
  end

  defp extract_semitones(%{semitones: st}) when is_list(st), do: st
  defp extract_semitones(st) when is_list(st), do: st
  defp extract_semitones(_), do: []

  defp extract_stats(%{} = map), do: map
  defp extract_stats(_), do: nil
end
