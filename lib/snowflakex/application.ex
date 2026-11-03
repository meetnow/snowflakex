# Created by Patrick Schneider on 03.11.2026.
# Copyright (c) 2026 MeetNow! GmbH

defmodule Snowflakex.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    machine_id = Application.get_env(:snowflakex, :machine_id)

    unless Snowflakex.Worker.valid_machine_id?(machine_id) do
      raise ArgumentError, """
      Snowflakex requires a machine id between 0 and #{Snowflakex.max_machine_id()}, got: \
      #{inspect(machine_id)}

      Configure it in your application's config, for example in config/runtime.exs:

          config :snowflakex, machine_id: 123
      """
    end

    children = [{Snowflakex.Worker, machine_id: machine_id}]
    Supervisor.start_link(children, strategy: :one_for_one, name: Snowflakex.Supervisor)
  end
end
