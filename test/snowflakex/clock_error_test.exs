# Created by Patrick Schneider on 03.11.2026.
# Copyright (c) 2026 MeetNow! GmbH

defmodule Snowflakex.ClockErrorTest do
  # Not async, as it manipulates the globally registered worker.
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog

  setup do
    original = :sys.get_state(Snowflakex.Worker)
    :sys.replace_state(Snowflakex.Worker, &%{&1 | last_ts: &1.last_ts + 60_000})
    on_exit(fn -> :sys.replace_state(Snowflakex.Worker, fn _ -> original end) end)
  end

  test "new/0 returns the error message" do
    capture_log(fn ->
      assert {:error, "Clock moved backwards. Refusing to generate an ID for " <> _} =
               Snowflakex.new()
    end)
  end

  test "new!/0 raises Snowflakex.ClockError" do
    capture_log(fn ->
      error = assert_raise Snowflakex.ClockError, fn -> Snowflakex.new!() end
      assert error.remaining > 0
      assert Exception.message(error) =~ "#{error.remaining} milliseconds"
    end)
  end
end
