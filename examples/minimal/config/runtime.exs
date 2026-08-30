import Config

config :minimal, greeting: System.get_env("GREETING", "hello from a scratch image")
