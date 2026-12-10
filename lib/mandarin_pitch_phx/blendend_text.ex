defmodule MandarinPitchPhx.BlendendText do
  @moduledoc """
  Text rendering and font resolution for Blend2D canvases.
  """

  use Blendend.Draw

  @han_family "FandolKai"
  @latin_family "Maplemono"

  @type script :: :han | :latin
  @type font_pair :: %{han: Blendend.Text.font(), latin: Blendend.Text.font()}

  @doc """
  Builds a pair of `Blendend.Text.Font` handles (`%{han: ..., latin: ...}`) at `size`.

  Options:
    * `:han_style` - style for FandolKai (default `"Regular"`)
    * `:latin_style` - style for Firamononerdfontpropo (default `"Regular"`)
  """
  @spec font_pair(number(), keyword()) :: font_pair()
  def font_pair(size, opts \\ []) do
    han_style = Keyword.get(opts, :han_style, "Regular")
    latin_style = Keyword.get(opts, :latin_style, "Regular")

    han_path = resolve_han_font_path(han_style)
    latin_path = resolve_latin_font_path(latin_style, han_path)

    %{
      han: load_cached_font(han_path, size),
      latin: load_cached_font(latin_path, size)
    }
  end

  @doc """
  Resolves the font file path for Chinese (`FandolKai`) characters, with fallbacks.
  """
  @spec resolve_han_font_path(String.t()) :: String.t()
  def resolve_han_font_path(style \\ "Regular") do
    case MandarinPitchPhx.Fonts.lookup(@han_family, style) do
      {:ok, %{absolute_path: path}} ->
        path

      _ ->
        case MandarinPitchPhx.Fonts.all() do
          [%{variations: [%{absolute_path: path} | _]} | _] ->
            path

          _ ->
            fallback_font_path()
        end
    end
  end

  @doc """
  Resolves the font file path for Latin/numeric characters (`Firamononerdfontpropo`),
  falling back to `han_fallback` if unavailable.
  """
  @spec resolve_latin_font_path(String.t(), String.t() | nil) :: String.t()
  def resolve_latin_font_path(style \\ "Regular", han_fallback \\ nil) do
    case MandarinPitchPhx.Fonts.lookup(@latin_family, style) do
      {:ok, %{absolute_path: path}} ->
        path

      _ ->
        han_fallback || resolve_han_font_path("Regular")
    end
  end

  @doc """
  Loads and caches a `Blendend.Text.Face` in `:persistent_term` and creates a font handle at `size`.
  """
  @spec load_cached_font(String.t(), number()) :: Blendend.Text.font()
  def load_cached_font(path, size) do
    face =
      case :persistent_term.get({__MODULE__, :font_face, path}, nil) do
        nil ->
          loaded = Blendend.Text.Face.load!(path)
          :persistent_term.put({__MODULE__, :font_face, path}, loaded)
          loaded

        cached ->
          cached
      end

    Blendend.Text.Font.create!(face, size)
  end

  @doc """
  Splits a string into contiguous `{:han, segment}` and `{:latin, segment}` runs.
  """
  @spec split_runs(String.t()) :: [{script(), String.t()}]
  def split_runs(""), do: []

  def split_runs(string) when is_binary(string) do
    string
    |> String.graphemes()
    |> Enum.chunk_by(&classify_grapheme/1)
    |> Enum.map(fn [first | _] = group ->
      {classify_grapheme(first), IO.iodata_to_binary(group)}
    end)
  end

  @doc """
  Computes total horizontal advance width of `string` across its script runs using `font_pair`.
  """
  @spec measure_width(font_pair(), String.t()) :: float()
  def measure_width(fonts, string) when is_binary(string) do
    string
    |> split_runs()
    |> Enum.reduce(0.0, fn {script, segment}, acc ->
      font = Map.fetch!(fonts, script)
      shaped = normalize_segment(script, segment)
      acc + segment_advance(font, shaped)
    end)
  end

  @doc """
  Draws mixed Han/Latin text onto the active `Blendend.Draw` canvas, switching between
  `fonts.han` and `fonts.latin` per run and advancing the horizontal cursor accurately.
  """
  @spec draw_text(font_pair(), number(), number(), String.t(), keyword()) :: :ok
  def draw_text(fonts, x, y, string, opts \\ [])

  def draw_text(_fonts, _x, _y, "", _opts), do: :ok

  def draw_text(fonts, x, y, string, opts) when is_binary(string) do
    string
    |> split_runs()
    |> Enum.reduce(x * 1.0, fn {script, segment}, cursor_x ->
      font = Map.fetch!(fonts, script)
      shaped = normalize_segment(script, segment)
      text(font, cursor_x, y, shaped, opts)
      cursor_x + segment_advance(font, shaped)
    end)

    :ok
  end

  # FiraMonoNerdFontPropo relies on decomposed combining marks for 3rd-tone / u-umlaut vowels
  defp normalize_segment(:latin, segment), do: String.normalize(segment, :nfd)
  defp normalize_segment(:han, segment), do: segment

  defp classify_grapheme(<<cp::utf8>> = grapheme) do
    if cp not in 0x2FF0..0x2FFF and Regex.match?(~r/\p{Han}/u, grapheme) do
      :han
    else
      :latin
    end
  end

  defp classify_grapheme(_), do: :latin

  defp segment_advance(font, segment) do
    case Blendend.Text.metrics(font, segment) do
      {:ok, %{"advance_x" => adv}} -> adv
      _ -> 0.0
    end
  end

  defp fallback_font_path do
    candidates = [
      Path.join(
        Application.app_dir(:MandarinPitchPhx, "priv/fonts"),
        "DroidSansFallbackFull.ttf"
      ),
      "apps/MandarinPitchPhx/priv/fonts/DroidSansFallbackFull.ttf",
      "/usr/share/fonts/TTF/DroidSansFallbackFull.ttf"
    ]

    Enum.find(candidates, "/usr/share/fonts/TTF/DroidSansFallbackFull.ttf", &File.exists?/1)
  rescue
    _ -> "/usr/share/fonts/TTF/DroidSansFallbackFull.ttf"
  end
end
