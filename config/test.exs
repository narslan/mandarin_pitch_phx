import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :mandarin_pitch_phx, MandarinPitchPhxWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "Zk43m1blpJbaRQXMBS6DWnxpq3RNy2mPtXhlGq7NvLHnLJZwR4Hb8DBGc3df53k4",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
