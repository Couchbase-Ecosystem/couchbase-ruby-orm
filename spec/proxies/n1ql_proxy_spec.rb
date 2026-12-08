require 'couchbase-orm/proxies/n1ql_proxy'
require 'couchbase-orm/proxies/results_proxy'

RSpec.describe CouchbaseOrm::N1qlProxy do
    let(:result_class) do
        Class.new do
            attr_reader :rows, :calls

            def initialize(rows, sql = "select\n1")
                @rows = rows
                @sql = sql
                @calls = 0
            end

            def meta_data
                :meta
            end

            def with_args(a, b: 2, &block)
                [a, b, block&.call]
            end

            def fluent
                self.class.new(@rows, @sql)
            end

            def to_s
                @sql
            end
        end
    end

    let(:rows) { %w[a b c] }
    let(:wrapped) { result_class.new(rows) }
    let(:proxy) { described_class.new(wrapped) }

    describe '#results' do
        it 'returns a ResultsProxy of the rows' do
            expect(proxy.results).to be_a(CouchbaseOrm::ResultsProxy)
            expect(proxy.results.to_a).to eq(rows)
        end

        it 'memoizes the results' do
            expect(proxy.results).to equal(proxy.results)
        end

        it 'maps rows with the block form' do
            expect(proxy.results { |r| r.upcase }.to_a).to eq(%w[A B C])
        end

        it 'returns the memoized value even if a later call gives a different block' do
            first = proxy.results { |r| r.upcase }
            expect(proxy.results { |r| r * 2 }).to equal(first)
        end

        it 'does not share memoized results between proxies' do
            other = described_class.new(result_class.new(%w[x], 'select 2'))
            expect(proxy.results.to_a).to eq(rows)
            expect(other.results.to_a).to eq(%w[x])
        end
    end

    describe '#to_s' do
        it 'flattens newlines of the wrapped query' do
            expect(proxy.to_s).to eq('select 1')
        end
    end

    describe 'delegation' do
        it 'delegates wrapped methods' do
            expect(proxy.meta_data).to eq(:meta)
            expect(proxy.rows).to equal(rows)
        end

        it 'passes args, kwargs and blocks' do
            expect(proxy.with_args(1, b: 3) { :blk }).to eq([1, 3, :blk])
        end

        it 'returns the proxy when the wrapped method returns the wrapped class' do
            expect(proxy.fluent).to equal(proxy)
        end

        it 'does not leak wrapped methods between proxies over different classes' do
            other_class = Class.new { def rows; [1]; end; def only_here; :yes; end }
            other = described_class.new(other_class.new)
            expect(other.only_here).to eq(:yes)
            expect(proxy.respond_to?(:only_here)).to be(false)
            expect(other.respond_to?(:meta_data)).to be(false)
        end

        it 'falls back to the results for Array-like calls' do
            expect(proxy.count).to eq(3)
            expect(proxy.first).to eq('a')
            expect(proxy.map(&:upcase)).to eq(%w[A B C])
            expect(proxy.to_a).to eq(rows)
            seen = []
            proxy.each { |r| seen << r }
            expect(seen).to eq(rows)
        end

        it 'raises NoMethodError for methods nobody knows' do
            expect { proxy.definitely_not_a_method }.to raise_error(NoMethodError)
        end
    end

    it 'does not modify the class when instantiated' do
        before = described_class.instance_methods(false).sort
        described_class.new(wrapped)
        described_class.new(Class.new { def rows; []; end; def extra; end }.new)
        expect(described_class.instance_methods(false).sort).to eq(before)
    end
end
