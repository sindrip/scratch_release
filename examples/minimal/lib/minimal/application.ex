defmodule Minimal.Application do
  @moduledoc false

  use Application

  require Logger

  @impl true
  def start(_type, _args) do
    Logger.info(Application.fetch_env!(:minimal, :greeting))

    children = [
      # Exit once boot has finished so `docker run` returns; a real
      # application keeps its supervision tree running instead.
      {Task,
       fn ->
         Process.sleep(500)
         System.stop(0)
       end}
    ]

    Supervisor.start_link(children, strategy: :one_for_one, name: Minimal.Supervisor)
  end
end
