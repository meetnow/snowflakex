# Created by Patrick Schneider on 03.11.2026.
# Copyright (c) 2026 MeetNow! GmbH

defmodule SnowflakexTest do
  use ExUnit.Case, async: true
  doctest Snowflakex

  describe "new/0" do
    test "returns positive integers that fit into 63 bits" do
      assert {:ok, id} = Snowflakex.new()
      assert is_integer(id)
      assert id > 0 and id < Bitwise.bsl(1, 63)
    end

    test "returns strictly increasing IDs" do
      ids = for _ <- 1..10_000, do: Snowflakex.new!()
      assert ids == Enum.sort(ids)
      assert ids == Enum.dedup(ids)
    end

    test "returns unique IDs to concurrent callers" do
      ids =
        1..50
        |> Task.async_stream(fn _ -> for _ <- 1..1_000, do: Snowflakex.new!() end)
        |> Enum.flat_map(fn {:ok, ids} -> ids end)

      assert length(ids) == 50_000
      assert length(Enum.uniq(ids)) == 50_000
    end

    test "embeds the configured machine id and the current time" do
      before = System.system_time(:millisecond)
      id = Snowflakex.new!()
      later = System.system_time(:millisecond)

      assert %{machine_id: 42, timestamp: timestamp} = Snowflakex.decompose(id)
      assert timestamp in before..later
    end
  end

  describe "decompose/1" do
    test "reverses compose/3" do
      for {ts, machine_id, seq} <- [{0, 0, 0}, {123_456_789, 1023, 4095}, {1, 512, 1}] do
        id = Snowflakex.compose(ts, machine_id, seq)

        assert Snowflakex.decompose(id) == %{
                 timestamp: ts + Snowflakex.epoch(),
                 machine_id: machine_id,
                 sequence: seq
               }
      end
    end

    test "rejects non-snowflakes" do
      assert_raise FunctionClauseError, fn -> Snowflakex.decompose(-1) end
      assert_raise MatchError, fn -> Snowflakex.decompose(Bitwise.bsl(1, 63)) end
    end
  end
end
