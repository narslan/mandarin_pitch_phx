[0.2.0]

Added

• Inline Light / Dark Theme Switcher: Added a compact Light / Dark pill switcher inside the Acoustic Pitch Contour card header with persistent localStorage synchronization across page reloads.
• Blendend Ecosystem Dependencies: Added blendend_font and blendend_palette, and upgraded blendend to ~> 0.4.3.

Changed

• Standalone Semantic CSS: Removed Tailwind CSS, DaisyUI, and Heroicons dependencies in favor of a lightweight, self-contained app.css and inline <svg> icons aligned with Fèngmò.
• Harmonized Renderer Palettes: Updated MandarinPitchPhx.AnalysisRenderer light and dark color schemes to match Fèngmò's semantic roles with centralized safe_draw/1 error handling.
• Streamlined Layout: Removed the top navbar header from Layouts.app to dedicate full vertical space to the two-column vocal capture and contour studio.
• Elixir Version: Bumped minimum Elixir requirement in mix.exs and README.md to ~> 1.18.

Fixed

• Removed duplicate id="pitch-studio-root" wrapper in PitchLive and unified theme persistence across root.html.heex, app.js, and PitchLive.
