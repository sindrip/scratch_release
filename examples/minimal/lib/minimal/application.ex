defmodule Minimal.Application do
  @moduledoc false

  use Application

  require Logger

  @impl true
  def start(_type, _args) do
    Logger.info(Application.fetch_env!(:minimal, :greeting))

    # By default exit once boot has finished so `docker run` returns; set
    # STAY_RUNNING=1 to keep the node up (e.g. to try `bin/minimal rpc`).
    children =
      if Application.fetch_env!(:minimal, :stop_after_boot) do
        [
          {Task,
           fn ->
             Process.sleep(500)
             System.stop(0)
           end}
        ]
      else
        []
      end

    Supervisor.start_link(children, strategy: :one_for_one, name: Minimal.Supervisor)
  end
end
