# frozen_string_literal: true

require File.expand_path("../support", __FILE__)

class N1QLTest < CouchbaseOrm::Base
    attribute :name, type: String
    attribute :lastname, type: String
    enum rating: [:awesome, :good, :okay, :bad], default: :okay

    n1ql :by_custom_rating, emit_key: [:rating], query_fn: proc { |bucket, _values, options|
        cluster.query("SELECT raw meta().id FROM `#{bucket.name}` WHERE type = 'n1_ql_test' AND rating IN [1, 2] ORDER BY name ASC", options)
    }
    n1ql :by_name, emit_key: [:name]
    n1ql :by_lastname, emit_key: [:lastname]
    n1ql :by_rating_emit, emit_key: :rating

    n1ql :by_custom_rating_values, emit_key: [:rating], query_fn: proc { |bucket, values, options|
        cluster.query("SELECT raw meta().id FROM `#{bucket.name}` where type = 'n1_ql_test' AND rating IN #{quote(values[0])} ORDER BY name ASC", options)
    }
    n1ql :by_rating_reverse, emit_key: :rating, custom_order: "name DESC"
    n1ql :by_rating_without_docs, emit_key: :rating, include_docs: false

    # This generates both:
    # n1ql :by_rating, emit_key: :rating
    # def self.find_by_rating(rating); end  # also provide this helper function
    index_n1ql :rating
end

describe CouchbaseOrm::N1ql do
    before(:each) do
        N1QLTest.delete_all
    end
    
    it "should not allow n1ql to override existing methods" do
        expect { N1QLTest.n1ql :all }.to raise_error(ArgumentError)
    end

    it "should perform a query and return the n1ql" do
        N1QLTest.create! name: :bob
        docs = N1QLTest.all.collect { |ob|
            ob.name
        }
        expect(docs).to eq(%w[bob])
    end

    it "should query by non-nil value" do
        _anonymous = N1QLTest.create!
        bob = N1QLTest.create! name: :bob

        expect(N1QLTest.by_name(key: 'bob').to_a).to eq [bob]
    end

    it "should query by nil value" do
        anonymous = N1QLTest.create! lastname: "Anonymous"
        anonymous_no_property = N1QLTest.create! lastname: "Anonymous without name property"

        CouchbaseOrm::Connection.bucket.default_collection.mutate_in(anonymous_no_property.id, [
            Couchbase::MutateInSpec.remove("name"),
        ])

        anonymous_no_property.reload

        _bob = N1QLTest.create! name: :bob

        expect(N1QLTest.by_name(key: nil).to_a).to match_array [anonymous, anonymous_no_property]
    end

    it "should query all when key is not set" do
        anonymous = N1QLTest.create!
        bob = N1QLTest.create! name: :bob

        expect(N1QLTest.by_name.to_a).to eq [anonymous, bob]
    end


    it "should work with other keys" do
        N1QLTest.create! name: :bob, rating: :good
        N1QLTest.create! name: :jane, rating: :awesome
        N1QLTest.create! name: :greg, rating: :bad

        docs = N1QLTest.by_name(descending: true).collect { |ob|
            ob.name
        }
        expect(docs).to eq(%w[jane greg bob])

        docs = N1QLTest.by_rating(descending: true).collect { |ob|
            ob.rating
        }
        expect(docs).to eq([4, 2, 1])
    end

    it "should return matching results" do
        N1QLTest.create! name: :bob, rating: :awesome
        N1QLTest.create! name: :jane, rating: :awesome
        N1QLTest.create! name: :greg, rating: :bad
        N1QLTest.create! name: :mel, rating: :good

        docs = N1QLTest.find_by_rating(1).collect { |ob|
            ob.name
        }

        expect(Set.new(docs)).to eq(Set.new(%w[bob jane]))

        docs = N1QLTest.by_custom_rating().collect { |ob|
            ob.name
        }

        expect(Set.new(docs)).to eq(Set.new(%w[bob jane mel]))
    end

    it "should return matching results with reverse order" do
        N1QLTest.create! name: :bob, rating: :awesome
        N1QLTest.create! name: :jane, rating: :awesome
        N1QLTest.create! name: :greg, rating: :bad
        N1QLTest.create! name: :mel, rating: :good

        docs = N1QLTest.by_rating_reverse(key: 1).collect { |ob|
            ob.name
        }

        expect(docs).to eq(%w[jane bob])
    end

    it "should return matching results without full documents" do
        inst_bob = N1QLTest.create! name: :bob, rating: :awesome
        inst_jane = N1QLTest.create! name: :jane, rating: :awesome
        N1QLTest.create! name: :greg, rating: :bad
        N1QLTest.create! name: :mel, rating: :good

        docs = N1QLTest.by_rating_without_docs(key: 1)

        expect(Set.new(docs)).to eq(Set.new([inst_bob.id, inst_jane.id]))
    end

    it "should return matching results with nil usage" do
        N1QLTest.create! name: :bob, lastname: nil
        N1QLTest.create! name: :jane, lastname: "dupond"

        docs = N1QLTest.by_lastname(key: [nil]).collect { |ob|
            ob.name
        }
        expect(docs).to eq(%w[bob])
    end

    it "should allow storing quoting chars" do
        special_name = "O'Leary & Sons \"The best\" \\ between backslash \\"
        t = N1QLTest.create! name: special_name, rating: :awesome
        expect(N1QLTest.find(t.id).name).to eq(special_name)
        expect(N1QLTest.by_name(key: special_name).to_a.first).to eq(t)
        expect(N1QLTest.where(name: special_name).to_a.first).to eq(t)
    end
    it "should return matching results with custom n1ql query" do
        N1QLTest.create! name: :bob, rating: :awesome
        N1QLTest.create! name: :jane, rating: :awesome
        N1QLTest.create! name: :greg, rating: :bad
        N1QLTest.create! name: :mel, rating: :good


        docs = N1QLTest.by_custom_rating().collect { |ob|
            ob.name
        }

        expect(Set.new(docs)).to eq(Set.new(%w[bob jane mel]))

        docs = N1QLTest.by_custom_rating_values(key: [[1, 2]]).collect { |ob|
            ob.name
        }

        expect(Set.new(docs)).to eq(Set.new(%w[bob jane mel]))
    end

    it "should log the default scan_consistency when n1ql query is executed" do
        allow(CouchbaseOrm.logger).to receive(:debug)
        N1QLTest.by_rating_reverse()
        expect(CouchbaseOrm.logger).to have_received(:debug).at_least(:once) do |&block|
            msg = block ? block.call : nil
            msg == "N1QL query: select raw meta().id from `#{CouchbaseOrm::Connection.bucket.name}` where type=\"n1_ql_test\"  order by name DESC  params: [] return 0 rows with scan_consistency: #{described_class::DEFAULT_SCAN_CONSISTENCY}"
        end
    end

    it "should log the set scan_consistency when n1ql query is executed with a specific scan_consistency" do
        allow(CouchbaseOrm.logger).to receive(:debug)
        default_n1ql_config = CouchbaseOrm::N1ql.config
        CouchbaseOrm::N1ql.config({ scan_consistency: :not_bounded })
        N1QLTest.by_rating_reverse()
        expect(CouchbaseOrm.logger).to have_received(:debug).at_least(:once) do |&block|
            msg = block ? block.call : nil
            msg == "N1QL query: select raw meta().id from `#{CouchbaseOrm::Connection.bucket.name}` where type=\"n1_ql_test\"  order by name DESC  params: [] return 0 rows with scan_consistency: not_bounded"
        end

        CouchbaseOrm::N1ql.config(default_n1ql_config)
        N1QLTest.by_rating_reverse()
        expect(CouchbaseOrm.logger).to have_received(:debug).at_least(:once) do |&block|
            msg = block ? block.call : nil
            msg == "N1QL query: select raw meta().id from `#{CouchbaseOrm::Connection.bucket.name}` where type=\"n1_ql_test\"  order by name DESC  params: [] return 0 rows with scan_consistency: #{described_class::DEFAULT_SCAN_CONSISTENCY}"
        end
    end

    it "should use adhoc: true by default (no prepared statement plan caching)" do
        expect(Couchbase::Options::Query).to receive(:new).with(hash_including(adhoc: true)).and_call_original
        N1QLTest.by_rating_reverse()
    end

    it "should allow overriding adhoc per call to enable plan caching" do
        expect(Couchbase::Options::Query).to receive(:new).with(hash_including(adhoc: false)).and_call_original
        N1QLTest.by_rating_reverse(adhoc: false)
    end

    it "should respect N1ql.config adhoc setting" do
        default_config = CouchbaseOrm::N1ql.config
        CouchbaseOrm::N1ql.config({ adhoc: false })
        expect(Couchbase::Options::Query).to receive(:new).with(hash_including(adhoc: false)).and_call_original
        N1QLTest.by_rating_reverse()
    ensure
        CouchbaseOrm::N1ql.config(default_config)
    end

    after(:all) do
        N1QLTest.delete_all
    end
end

# The query and the document loads are stubbed: the number of fetches is under
# test, and the returned data alone cannot show it.
describe CouchbaseOrm::N1ql, 'batched document loading' do
    def stub_query_rows(ids)
        cluster = double('cluster', query: double('result', rows: ids))
        allow(N1QLTest).to receive_messages(bucket: double('bucket', name: 'bucket'), cluster: cluster)
    end

    it "should not fetch any document when the query returns no id" do
        stub_query_rows([])
        expect(N1QLTest).not_to receive(:find)

        docs = N1QLTest.by_name(key: 'bob')

        expect(docs).to be_a(CouchbaseOrm::ResultsProxy)
        expect(docs.to_a).to eq([])
    end

    it "should fetch a single id with one find call and wrap the document" do
        bob = N1QLTest.new(id: 'bob')
        stub_query_rows(['bob'])
        expect(N1QLTest).to receive(:find).once.with(['bob']).and_return(bob)

        docs = N1QLTest.by_name(key: 'bob')

        expect(docs).to be_a(CouchbaseOrm::ResultsProxy)
        expect(docs.to_a).to eq([bob])
    end

    it "should fetch multiple ids with one find call" do
        bob = N1QLTest.new(id: 'bob')
        jane = N1QLTest.new(id: 'jane')
        stub_query_rows(['bob', 'jane'])
        expect(N1QLTest).to receive(:find).once.with(['bob', 'jane']).and_return([bob, jane])

        docs = N1QLTest.by_name

        expect(docs).to be_a(CouchbaseOrm::ResultsProxy)
        expect(docs.to_a).to eq([bob, jane])
    end

    it "should propagate missing document errors" do
        stub_query_rows(['bob', 'missing'])
        allow(N1QLTest).to receive(:find).and_raise(Couchbase::Error::DocumentNotFound)

        expect { N1QLTest.by_name }.to raise_error(Couchbase::Error::DocumentNotFound)
    end
end
