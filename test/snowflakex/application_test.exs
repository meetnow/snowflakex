# Created by Patrick Schneider on 03.11.2026.
# Copyright (c) 2026 MeetNow! GmbH

defmodule Snowflakex.ApplicationTest do
  # Not async, as it manipulates the application environment.
  use ExUnit.Case, async: false

  setup do
    machine_id = Application.fetch_env!(:snowflakex, :machine_id)
    on_exit(fn -> Application.put_env(:snowflakex, :machine_id, machine_id) end)
  end

  test "refuses to start without a valid machine id" do
    for machine_id <- [nil, 1024] do
      Application.put_env(:snowflakex, :machine_id, machine_id)

      assert_raise ArgumentError, ~r/config :snowflakex, machine_id: 123/, fn ->
        Snowflakex.Application.start(:normal, [])
      end
    end
  end
end
