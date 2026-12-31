# frozen_string_literal: true

require "test_helper"

module Prometheus
  class SerializerTest < Minitest::Test
    def test_run_with_no_aggregations
      serializer = described_class.new(
        [::StatsD::Instrument::DogStatsDDatagram.new("foo:1|d|#lab1:1,lab2:2,skipped")],
        nil,
        nil,
        nil,
        nil,
      )
      output = serializer.run
      decoded_output = ::Prometheus::WriteRequest.decode(output)
      timeseries = decoded_output.timeseries
      assert_equal(1, timeseries.length)

      metric = timeseries[0]
      assert_equal(["__name__", "lab1", "lab2"].sort, metric.labels.map(&:name).sort)
      assert_equal(
        [
          ::Prometheus::Label.new(name: "__name__", value: "foo"),
          ::Prometheus::Label.new(name: "lab1", value: "1"),
          ::Prometheus::Label.new(name: "lab2", value: "2"),
        ],
        metric.labels.select { |label| ["__name__", "lab1", "lab2"].include?(label.name) },
      )
      assert_equal(1, metric.samples[0]&.value)
    end

    def test_run_with_type_label
      serializer = described_class.new(
        [
          ::StatsD::Instrument::DogStatsDDatagram.new("hits.total:3|c|#lab1:1"),
          ::StatsD::Instrument::DogStatsDDatagram.new("queue_depth:7|g"),
          ::StatsD::Instrument::DogStatsDDatagram.new("latency.sum:12|ms"),
        ],
        nil,
        nil,
        "4",
        "0",
        type_label: "statsd_type",
      )
      timeseries = ::Prometheus::WriteRequest.decode(serializer.run).timeseries

      types = timeseries.to_h do |ts|
        [ts.labels.find { |l| l.name == "__name__" }.value, ts.labels.find { |l| l.name == "statsd_type" }.value]
      end
      assert_equal({ "hits_total" => "c", "queue_depth" => "g", "latency_sum" => "ms" }, types)
      assert_equal(["__name__", "dyno_number", "lab1", "statsd_type", "worker_index"], timeseries[0].labels.map(&:name).sort)
    end

    def test_run_without_type_label_emits_no_type_label
      serializer = described_class.new([::StatsD::Instrument::DogStatsDDatagram.new("queue_depth:7|g")], nil, nil, nil, nil)
      timeseries = ::Prometheus::WriteRequest.decode(serializer.run).timeseries
      assert_equal(["__name__"], timeseries[0].labels.map(&:name))
    end

    private

    def described_class
      StatsD::Instrument::Prometheus::Serializer
    end
  end
end
