# frozen_string_literal: true

# STAND-IN benchmark: compares the cost of instantiating the old N1qlProxy
# (benchmark/legacy_n1ql_proxy.rb, a verbatim copy of the pre-refactor class)
# with the current one, over a fake result object exposing ~120 public methods.
#
# It uses NO Couchbase SDK and NO real Couchbase::Cluster::QueryResult, so the
# numbers are NOT production measurements. Repeat on Ruby 4.0 with a real
# QueryResult before quoting any gain.
#
#   ruby -I lib -r couchbase-orm benchmark/n1ql_proxy_instantiation.rb

require 'benchmark'
require 'couchbase-orm'
require 'couchbase-orm/proxies/n1ql_proxy'
require_relative 'legacy_n1ql_proxy'

fake = Class.new do
    def rows; []; end
    120.times { |i| define_method("method_#{i}") { i } }
end

n = 2_000
obj = fake.new
puts "Ruby #{RUBY_VERSION}, wrapped public methods: #{obj.public_methods.size}, iterations: #{n}"
Benchmark.bm(8) do |x|
    x.report('legacy') { n.times { CouchbaseOrm::LegacyN1qlProxy.new(obj) } }
    x.report('current') { n.times { CouchbaseOrm::N1qlProxy.new(obj) } }
end
