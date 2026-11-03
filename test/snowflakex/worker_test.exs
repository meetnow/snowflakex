# Created by Patrick Schneider on 03.11.2026.
# Copyright (c) 2026 MeetNow! GmbH

defmodule Snowflakex.WorkerTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Snowflakex.Worker

  @max_sequence 4095

  describe "next/2" do
    setup do
      %{state: %{machine_id: 7, last_ts: 1_000, seq: 0}}
    end

    test "increments the sequence within the same millisecond", %{state: state} do
      assert {:ok, id, state} = Worker.next(state, 1_000)
      assert state.seq == 1
      assert %{sequence: 1, machine_id: 7} = Snowflakex.decompose(id)

      assert {:ok, id2, %{seq: 2}} = Worker.next(state, 1_000)
      assert id2 == id + 1
    end

    test "resets the sequence when time advances", %{state: state} do
      state = %{state | seq: 17}
      assert {:ok, id, %{last_ts: 1_005, seq: 0}} = Worker.next(state, 1_005)

      assert Snowflakex.decompose(id) == %{
               timestamp: 1_005 + Snowflakex.epoch(),
               machine_id: 7,
               sequence: 0
             }
    end

    test "reports an exhausted sequence", %{state: state} do
      state = %{state | seq: @max_sequence}
      assert Worker.next(state, 1_000) == :exhausted
      assert {:ok, _id, %{seq: 0}} = Worker.next(state, 1_001)
    end

    test "refuses to go back in time", %{state: state} do
      assert Worker.next(state, 990) == {:error, 10}
    end

    test "never reuses the starting millisecond after a restart" do
      state = Worker.initial_state(7, 1_000)
      assert Worker.next(state, 1_000) == :exhausted
      assert {:ok, _id, _state} = Worker.next(state, 1_001)
    end
  end

  describe "server" do
    test "generates IDs with its own machine id" do
      pid = start_supervised!({Worker, machine_id: 1023, name: nil})

      assert {:ok, id} = GenServer.call(pid, :new)
      assert %{machine_id: 1023} = Snowflakex.decompose(id)
    end

    test "rejects requests while the clock is behind" do
      pid = start_supervised!({Worker, machine_id: 1, name: nil})
      :sys.replace_state(pid, &%{&1 | last_ts: &1.last_ts + 60_000})

      log =
        capture_log(fn ->
          assert {:error, %Snowflakex.ClockError{remaining: remaining}} =
                   GenServer.call(pid, :new)

          assert remaining in 59_000..60_000
        end)

      assert log =~ "Clock is moving backwards"
    end

    test "validates the machine id" do
      for machine_id <- [nil, -1, 1024, "1"] do
        assert_raise ArgumentError, ~r/:machine_id/, fn ->
          Worker.start_link(machine_id: machine_id, name: nil)
        end
      end
    end
  end
end
