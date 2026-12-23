# frozen_string_literal: true, encoding: ASCII-8BIT

require File.expand_path("../support", __FILE__)

shared_examples "has_many example" do |parameter|
    before :all do
        @context = parameter[:context].to_s
        @rating_test_class = Kernel.const_get("Rating#{@context.camelize}Test".classify)
        @object_test_class = Kernel.const_get("Object#{@context.camelize}Test".classify)
        @object_rating_test_class = Kernel.const_get("ObjectRating#{@context.camelize}Test".classify)

        @rating_test_class.delete_all
        @object_test_class.delete_all
        @object_rating_test_class.delete_all
    end

    after :each do
        @rating_test_class.delete_all
        @object_test_class.delete_all
        @object_rating_test_class.delete_all
    end

    it "should return matching results" do
        first = @object_test_class.create! name: :bob
        second = @object_test_class.create! name: :jane

        rate = @rating_test_class.create! rating: :awesome, "object_#{@context}_test": first
        @rating_test_class.create! rating: :bad, "object_#{@context}_test": second
        @rating_test_class.create! rating: :good, "object_#{@context}_test": first

        expect(rate.try("object_#{@context}_test_id")).to eq(first.id)
        expect(@rating_test_class.respond_to?(:"find_by_object_#{@context}_test_id")).to be(true)
        expect(first.respond_to?(:"rating_#{@context}_tests")).to be(true)

        docs = first.try(:"rating_#{@context}_tests").collect(&:rating)

        expect(docs).to match_array([1, 2])

        first.destroy
        expect { @rating_test_class.find rate.id }.to raise_error(Couchbase::Error::DocumentNotFound)
        expect(@rating_test_class.send(:"#{@context}_all").count).to be(1)
    end

    it "should work through a join model" do
        first = @object_test_class.create! name: :bob
        second = @object_test_class.create! name: :jane

        rate1 = @rating_test_class.create! rating: :awesome, "object_#{@context}_test": first
        _rate2 = @rating_test_class.create! rating: :bad, "object_#{@context}_test": second
        _rate3 = @rating_test_class.create! rating: :good, "object_#{@context}_test": first

        ort = @object_rating_test_class.create! "object_#{@context}_test": first, "rating_#{@context}_test": rate1
        @object_rating_test_class.create! "object_#{@context}_test": second, "rating_#{@context}_test": rate1

        expect(ort.try(:"rating_#{@context}_test_id".to_sym)).to eq(rate1.id)
        expect(rate1.respond_to?(:"object_#{@context}_tests")).to be(true)
        docs = rate1.try(:"object_#{@context}_tests").collect(&:name)

        expect(docs).to match_array(['bob', 'jane'])
    end

    it "should work with new objects not yet saved" do
        existing_object = @object_test_class.create! name: :bob
        expect(existing_object.send(:"rating_#{@context}_tests")).to be_empty

        @rating_test_class.create! rating: :good, "object_#{@context}_test": existing_object
    
        new_object = @object_test_class.new name: :jane
        expect(new_object.send(:"rating_#{@context}_tests")).to be_empty
    end

end

describe CouchbaseOrm::HasMany do
    it 'rejects types other than :n1ql' do
        expect {
            class HasManyRemovedViewTypeTest < CouchbaseOrm::Base
                has_many :object_n1ql_tests, type: :view
            end
        }.to raise_error(ArgumentError, /not supported/)
    end

    context 'with n1ql' do
        class ObjectRatingN1qlTest < CouchbaseOrm::Base
            join :object_n1ql_test, :rating_n1ql_test

            n1ql :n1ql_all
        end

        class RatingN1qlTest < CouchbaseOrm::Base
            enum rating: [:awesome, :good, :okay, :bad], default: :okay
            belongs_to :object_n1ql_test

            has_many :object_n1ql_tests, through: :object_rating_n1ql_test
        
            n1ql :n1ql_all
        end

        class ObjectN1qlTest < CouchbaseOrm::Base
            attribute :name, type: String

            has_many :rating_n1ql_tests, dependent: :destroy

            n1ql :n1ql_all
        end

        include_examples("has_many example", context: :n1ql)
    end

    # The query and the document loads are stubbed: the number of fetches is under
    # test, and the returned data alone cannot show it.
    context 'batched document loading' do
        def stub_query_rows(model, ids)
            cluster = double('cluster', query: double('result', rows: ids))
            allow(model).to receive_messages(bucket: double('bucket', name: 'bucket'), cluster: cluster)
        end

        context 'through a join model' do
            let(:rating) { RatingN1qlTest.new(id: 'rating') }

            before do
                expect(ObjectRatingN1qlTest).not_to receive(:find)
            end

            it "should not fetch any document without associated ids" do
                stub_query_rows(ObjectRatingN1qlTest, [])
                expect(ObjectN1qlTest).not_to receive(:find)

                expect(rating.object_n1ql_tests).to be_a(CouchbaseOrm::ResultsProxy)
                expect(rating.object_n1ql_tests.to_a).to eq([])
            end

            it "should fetch a single id with one find call and wrap the document" do
                bob = ObjectN1qlTest.new(id: 'bob')
                stub_query_rows(ObjectRatingN1qlTest, ['bob'])
                expect(ObjectN1qlTest).to receive(:find).once.with(['bob']).and_return(bob)

                expect(rating.object_n1ql_tests).to be_a(CouchbaseOrm::ResultsProxy)
                expect(rating.object_n1ql_tests.to_a).to eq([bob])
            end

            it "should fetch multiple ids with one find call" do
                bob = ObjectN1qlTest.new(id: 'bob')
                jane = ObjectN1qlTest.new(id: 'jane')
                stub_query_rows(ObjectRatingN1qlTest, ['bob', 'jane'])
                expect(ObjectN1qlTest).to receive(:find).once.with(['bob', 'jane']).and_return([bob, jane])

                expect(rating.object_n1ql_tests).to be_a(CouchbaseOrm::ResultsProxy)
                expect(rating.object_n1ql_tests.to_a).to eq([bob, jane])
            end

            it "should propagate missing document errors" do
                stub_query_rows(ObjectRatingN1qlTest, ['bob', 'missing'])
                allow(ObjectN1qlTest).to receive(:find).and_raise(Couchbase::Error::DocumentNotFound)

                expect { rating.object_n1ql_tests }.to raise_error(Couchbase::Error::DocumentNotFound)
            end
        end

        it "should fetch the documents of a direct association with one find call" do
            first = RatingN1qlTest.new(id: 'first')
            second = RatingN1qlTest.new(id: 'second')
            stub_query_rows(RatingN1qlTest, ['first', 'second'])
            expect(RatingN1qlTest).to receive(:find).once.with(['first', 'second']).and_return([first, second])

            docs = ObjectN1qlTest.new(id: 'bob').rating_n1ql_tests

            expect(docs).to be_a(CouchbaseOrm::ResultsProxy)
            expect(docs.to_a).to eq([first, second])
        end
    end
end
