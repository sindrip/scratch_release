import Config

config :minimal,
  greeting: System.get_env("GREETING", "hello from a scratch image"),
  stop_after_boot: System.get_env("STAY_RUNNING") == nil
