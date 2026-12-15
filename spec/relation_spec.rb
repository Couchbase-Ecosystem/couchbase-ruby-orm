# frozen_string_literal: true, encoding: ASCII-8BIT

require File.expand_path("../support", __FILE__)

class NestedRelationModel < CouchbaseOrm::NestedDocument
  attribute :name, :string
  attribute :age, :integer
end

class PathRelationModel < CouchbaseOrm::NestedDocument
    attribute :pathelement, :nested, type: PathRelationModel
    attribute :children, :array, type: NestedRelationModel
end

class RelationModel < CouchbaseOrm::Base
    attribute :name, :string
    attribute :last_name, :string
    attribute :active, :boolean
    attribute :age, :integer
    attribute :children, :array, type: NestedRelationModel
    attribute :pathelement, :nested, type: PathRelationModel
    def self.adult
        where(age: {_gte: 18})
    end

    def self.active
        where(active: true)
    end
end

describe CouchbaseOrm::Relation do
    before(:each) do
        RelationModel.delete_all
        CouchbaseOrm.logger.debug "Cleaned before tests"
    end

    after(:all) do
        CouchbaseOrm.logger.debug "Cleanup after all tests"
        RelationModel.delete_all
    end

    it "should return a relation" do
        expect(RelationModel.all).to be_a(CouchbaseOrm::Relation::CouchbaseOrm_Relation)
    end

    it "should query with conditions" do
        RelationModel.create! name: :bob, active: true, age: 10
        RelationModel.create! name: :alice, active: true, age: 20
        RelationModel.create! name: :john, active: false, age: 30
        expect(RelationModel.where(active: true).count).to eq(2)
        expect(RelationModel.where(active: true).size).to eq(2)

        expect(RelationModel.where(active: true).to_a.map(&:name)).to match_array(%w[bob alice])
        expect(RelationModel.where(active: true).where(age: 10).to_a.map(&:name)).to match_array(%w[bob])
    end

    it "should query with merged conditions" do
        RelationModel.create! name: :bob, active: true, age: 10
        RelationModel.create! name: :bob, active: false, age: 10
        RelationModel.create! name: :alice, active: true, age: 20
        RelationModel.create! name: :john, active: false, age: 30

        expect(RelationModel.where(active: true).where(name: 'bob').count).to eq(1)
    end

    it "should find_by conditions" do
        RelationModel.create! name: :bob, active: true, age: 10
        m = RelationModel.create! name: :bob, active: false, age: 10
        RelationModel.create! name: :alice, active: true, age: 20
        RelationModel.create! name: :alice, active: false, age: 20

        expect(RelationModel.where(name: 'bob').find_by(active: false)).to eq(m)
        expect(RelationModel.find_by(name: 'bob', active: false)).to eq(m)
    end

    it "should count without loading models" do
        RelationModel.create! name: :bob, active: true, age: 10
        RelationModel.create! name: :alice, active: false, age: 20

        expect(RelationModel).not_to receive(:find)

        expect(RelationModel.where(active: true).count).to eq(1)
    end

    it "Should delete_all" do
        RelationModel.create!
        RelationModel.create!
        RelationModel.delete_all
        expect(RelationModel.ids).to match_array([])
    end

    it "Should delete_all with conditions" do
        RelationModel.create!
        jane = RelationModel.create! name: "Jane"
        RelationModel.where(name: nil).delete_all
        expect(RelationModel.ids).to match_array([jane.id])
    end

    it "Should query ids" do
        expect(RelationModel.ids).to match_array([])
        m1 = RelationModel.create!
        m2 = RelationModel.create!
        expect(RelationModel.ids).to match_array([m1.id, m2.id])
    end

    it "Should query ids with conditions" do
        m1 = RelationModel.create!(active: true, name: "Jane")
        _m2 = RelationModel.create!(active: false, name: "Bob" )
        _m3 = RelationModel.create!(active: false, name: "Jane")
        expect(RelationModel.where(active: true, name: "Jane").ids).to match_array([m1.id])
    end

    it "Should query ids with conditions and limit" do
        RelationModel.create!(active: true, name: "Jane", age: 2)
        RelationModel.create!(active: false, name: "Bob", age: 3)
        m = RelationModel.create!(active: true, name: "Jane", age: 1)
        RelationModel.create!(active: false, name: "Jane", age: 0)

        expect(RelationModel.where(active: true, name: "Jane").order(:age).limit(1).ids).to match_array([m.id])
        expect(RelationModel.limit(1).where(active: true, name: "Jane").order(:age).ids).to match_array([m.id])
    end

    it "Should query ids with order" do
        m1 = RelationModel.create!(age: 10, name: 'b')
        m2 = RelationModel.create!(age: 20, name: 'a')
        expect(RelationModel.order(age: :desc).ids).to match_array([m2.id, m1.id])
        expect(RelationModel.order(age: :asc).ids).to match_array([m1.id, m2.id])
        expect(RelationModel.order(name: :desc).ids).to match_array([m1.id, m2.id])
        expect(RelationModel.order(name: :asc).ids).to match_array([m2.id, m1.id])
        expect(RelationModel.order(:name).ids).to match_array([m2.id, m1.id])
        expect(RelationModel.order(:age).ids).to match_array([m1.id, m2.id])
    end

    it "Should query with list order" do
        m1 = RelationModel.create!(age: 20, name: 'b')
        m2 = RelationModel.create!(age: 5, name: 'a')
        m3 = RelationModel.create!(age: 20, name: 'a')
        expect(RelationModel.order(:age, :name).ids).to match_array([m2.id, m3.id, m1.id])
    end

    it "Should query with chained order" do
        m1 = RelationModel.create!(age: 10, name: 'b')
        m2 = RelationModel.create!(age: 20, name: 'a')
        m3 = RelationModel.create!(age: 20, name: 'c')
        expect(RelationModel.order(age: :desc).order(name: :asc).ids).to match_array([m2.id, m3.id, m1.id])
    end

    it "Should query with order chained with list" do
        m1 = RelationModel.create!(age: 20, name: 'b')
        m2 = RelationModel.create!(age: 5, name: 'a')
        m3 = RelationModel.create!(age: 20, name: 'a', last_name: 'c')
        m4 = RelationModel.create!(age: 20, name: 'a', last_name: 'a')
        expect(RelationModel.order(:age, :name).order(:last_name).ids).to match_array([m2.id, m4.id, m3.id, m1.id])
    end

    it "Should query all" do
        m1 = RelationModel.create!(active: true)
        m2 = RelationModel.create!(active: false)
        expect(RelationModel.all).to match_array([m1, m2])
    end

    it "should query all with condition and order"  do
        m1 = RelationModel.create!(active: true, age: 10)
        m2 = RelationModel.create!(active: true, age: 20)
        _m3 = RelationModel.create!(active: false, age: 30)
        expect(RelationModel.where(active: true).order(age: :desc).all.to_a).to eq([m2, m1])
        expect(RelationModel.all.where(active: true).order(age: :asc).to_a).to eq([m1, m2])
    end

    it "should query by id" do
        m1 = RelationModel.create!(active: true, age: 10)
        m2 = RelationModel.create!(active: true, age: 20)
        _m3 = RelationModel.create!(active: false, age: 30)
        expect(RelationModel.where(id: [m1.id, m2.id])).to match_array([m1, m2])
    end

    it "should query first" do
        _m1 = RelationModel.create!(active: true, age: 10)
        m2 = RelationModel.create!(active: true, age: 20)
        _m3 = RelationModel.create!(active: false, age: 30)
        expect(RelationModel.where(active: true).order(age: :desc).first).to eq m2
    end

    it "should query array first" do
        _m1 = RelationModel.create!(active: true, age: 10)
        m2 = RelationModel.create!(active: true, age: 20)
        _m3 = RelationModel.create!(active: false, age: 30)
        expect(RelationModel.where(active: true).order(age: :desc)[0]).to eq m2
    end

    it "should query last" do
        _m1 = RelationModel.create!(active: true, age: 10)
        m2 = RelationModel.create!(active: true, age: 20)
        _m3 = RelationModel.create!(active: false, age: 30)
        expect(RelationModel.where(active: true).order(age: :asc).last).to eq m2
    end

    it "should return a relation when using not" do
        expect(RelationModel.not(active: true)).to be_a(CouchbaseOrm::Relation::CouchbaseOrm_Relation)
        expect(RelationModel.all.not(active: true)).to be_a(CouchbaseOrm::Relation::CouchbaseOrm_Relation)
    end

    it "should have a to_ary method" do
        expect(RelationModel.not(active: true)).to respond_to(:to_ary)
        expect(RelationModel.all.not(active: true)).to respond_to(:to_ary)
    end

    it "should have a each method" do
        expect(RelationModel.not(active: true)).to respond_to(:each)
        expect(RelationModel.all.not(active: true)).to respond_to(:each)
    end

    it "should pluck one element" do
        _m1 = RelationModel.create!(active: true, age: 10)
        _m2 = RelationModel.create!(active: true, age: 20)
        _m3 = RelationModel.create!(active: false, age: 30)
        expect(RelationModel.order(:age).pluck(:age)).to match_array([10, 20, 30])
    end

    it "should find one element" do
        _m1 = RelationModel.create!(active: true, age: 10)
        m2 = RelationModel.create!(active: true, age: 20)
        _m3 = RelationModel.create!(active: false, age: 30)
        expect(RelationModel.all.find do |m|
            m.age == 20
        end).to eq m2
    end

    it "should pluck several elements" do
        _m1 = RelationModel.create!(active: true, age: 10)
        _m2 = RelationModel.create!(active: true, age: 20)
        _m3 = RelationModel.create!(active: false, age: 30)
        expect(RelationModel.order(:age).pluck(:age, :active)).to match_array([[10, true], [20, true], [30, false]])
    end

    it "should query true boolean" do
        m1 = RelationModel.create!(active: true)
        _m2 = RelationModel.create!(active: false)
        _m3 = RelationModel.create!(active: nil)
        expect(RelationModel.where(active: true)).to match_array([m1])
    end

    it "should not query true boolean" do
        _m1 = RelationModel.create!(active: true)
        m2 = RelationModel.create!(active: false)
        _m3 = RelationModel.create!(active: nil)
        expect(RelationModel.not(active: true)).to match_array([m2]) # keep ActiveRecord compatibility by not returning _m3 
    end

    it "should query false boolean" do
        _m1 = RelationModel.create!(active: true)
        m2 = RelationModel.create!(active: false)
        _m3 = RelationModel.create!(active: nil)
        expect(RelationModel.where(active: false)).to match_array([m2])
    end

    it "should not query false boolean" do
        m1 = RelationModel.create!(active: true)
        _m2 = RelationModel.create!(active: false)
        _m3 = RelationModel.create!(active: nil)
        expect(RelationModel.not(active: false)).to match_array([m1]) # keep ActiveRecord compatibility by not returning _m3 
    end

    it "should query nil boolean" do
        _m1 = RelationModel.create!(active: true)
        _m2 = RelationModel.create!(active: false)
        m3 = RelationModel.create!(active: nil)
        expect(RelationModel.where(active: nil)).to match_array([m3])
    end

    it "should not query nil boolean" do
        m1 = RelationModel.create!(active: true)
        m2 = RelationModel.create!(active: false)
        _m3 = RelationModel.create!(active: nil)
        expect(RelationModel.not(active: nil)).to match_array([m1, m2])
    end

    it "should query nil and false boolean" do
        _m1 = RelationModel.create!(active: true)
        m2 = RelationModel.create!(active: false)
        m3 = RelationModel.create!(active: nil)
        expect(RelationModel.where(active: [false, nil])).to match_array([m2, m3])
    end

    it "should not query nil and false boolean" do
        m1 = RelationModel.create!(active: true)
        _m2 = RelationModel.create!(active: false)
        _m3 = RelationModel.create!(active: nil)
        expect(RelationModel.not(active: [false, nil])).to match_array([m1])
    end

    it "should query by string" do
        m1 = RelationModel.create!(age: 20, active: true)
        m2 = RelationModel.create!(age: 10, active: false)
        m3 = RelationModel.create!(age: 20, active: false)

        expect(RelationModel.where("active = true").count).to eq(1)
        expect(RelationModel.where("active = true")).to match_array([m1])
        expect(RelationModel.where("active = false")).to match_array([m2, m3])
        expect(RelationModel.where(age: 20).where("active = false")).to match_array([m3])
        expect(RelationModel.where("active = false").where(age: 20)).to match_array([m3])
    end

    it "is empty" do
        expect(RelationModel.empty?).to eq(true)
    end

    it "is not empty with a created model" do
        RelationModel.create!(active: true)
        expect(RelationModel.empty?).to eq(false)
    end

    describe "count queries" do
        def issued_statements
            statements = []
            allow(RelationModel.cluster).to receive(:query).and_wrap_original do |m, stmt, *args|
                statements << stmt
                m.call(stmt, *args)
            end
            yield
            statements
        end

        it "builds a count statement without order by" do
            n1ql, params = RelationModel.where(active: true, name: "Jane").send(:to_n1ql_count_with_params)
            expect(n1ql).to start_with("select raw count(1) from")
            expect(n1ql).to include("type = 'relation_model'")
            expect(n1ql).to include("active = $1")
            expect(n1ql).not_to include("order by")
            expect(params).to eq([true, "Jane"])
        end

        it "wraps limit in a subquery" do
            n1ql, _ = RelationModel.limit(2).send(:to_n1ql_count_with_params)
            expect(n1ql).to include("count(1) from (select raw meta().id")
            expect(n1ql).to include("limit 2")
            expect(n1ql).not_to include("order by")
        end

        it "counts all documents as an Integer" do
            3.times { RelationModel.create! }
            expect(RelationModel.count).to eq(3)
            expect(RelationModel.all.count).to be_a(Integer)
            expect(RelationModel.all.size).to eq(3)
            expect(RelationModel.all.length).to eq(3)
            expect(RelationModel.where(name: "nobody").count).to eq(0)
        end

        it "issues count( and no order by" do
            RelationModel.create!
            statements = issued_statements { RelationModel.where(active: nil).order(:name).count }
            expect(statements.length).to eq(1)
            expect(statements.first).to include("count(")
            expect(statements.first).not_to include("order by")
        end

        it "counts with hash, range, array and nil conditions" do
            RelationModel.create! name: "bob", active: true, age: 10
            RelationModel.create! name: "alice", active: true, age: 20
            RelationModel.create! name: "john", active: false, age: 30
            RelationModel.create! name: nil, active: nil, age: 40

            expect(RelationModel.where(age: { _gte: 20, _lt: 40 }).count).to eq(2)
            expect(RelationModel.where(age: 10..20).count).to eq(2)
            expect(RelationModel.where(name: ["bob", "alice"]).count).to eq(2)
            expect(RelationModel.where(name: nil).count).to eq(1)
            expect(RelationModel.where("age > 15").count).to eq(3)
        end

        it "counts with not" do
            RelationModel.create! name: "bob", active: true
            RelationModel.create! name: "alice", active: false
            expect(RelationModel.not(active: true).count).to eq(1)
        end

        it "counts min(count, limit)" do
            3.times { RelationModel.create!(active: true) }
            expect(RelationModel.where(active: true).limit(2).count).to eq(2)
            expect(RelationModel.where(active: true).limit(10).count).to eq(3)
            expect(RelationModel.where(active: true).limit(0).count).to eq(0)
        end

        it "empty? uses limit 1 without order by or loading documents" do
            expect(RelationModel).not_to receive(:find)
            statements = issued_statements { expect(RelationModel.where(active: true).empty?).to eq(true) }
            expect(statements.first).to include("limit 1")
            expect(statements.first).not_to include("order by")
            RelationModel.create!(active: true)
            expect(RelationModel.where(active: true).empty?).to eq(false)
            expect(RelationModel.where(active: false).empty?).to eq(true)
            expect(RelationModel.where(active: true).limit(0).empty?).to eq(true)
        end
    end

    describe "parameterized queries" do
        it "should return parameterized query with to_n1ql_with_params" do
            relation = RelationModel.where(active: true, name: "Jane")
            n1ql, params = relation.send(:to_n1ql_with_params)
            expect(n1ql).to include("type = 'relation_model'")
            expect(n1ql).to include("active = $1")
            expect(n1ql).to include("name = $2")
            expect(n1ql).not_to include("'Jane'")
            expect(params).to eq([true, "Jane"])
        end

        it "should parameterize NOT conditions" do
            relation = RelationModel.not(active: true)
            n1ql, params = relation.send(:to_n1ql_with_params)
            expect(n1ql).to include("active != $1")
            expect(params).to eq([true])
        end

        it "should parameterize range conditions" do
            relation = RelationModel.where(age: 10..30)
            n1ql, params = relation.send(:to_n1ql_with_params)
            expect(n1ql).to include("age >= $1")
            expect(n1ql).to include("age <= $2")
            expect(params).to eq([10, 30])
        end

        it "should parameterize hash operator conditions" do
            relation = RelationModel.where(age: { _gte: 18, _lt: 65 })
            n1ql, params = relation.send(:to_n1ql_with_params)
            expect(n1ql).to include("age >= $1")
            expect(n1ql).to include("age < $2")
            expect(params).to eq([18, 65])
        end

        it "should pass through string conditions without parameterization" do
            relation = RelationModel.where("active = true")
            n1ql, params = relation.send(:to_n1ql_with_params)
            expect(n1ql).to include("(active = true)")
            expect(params).to eq([])
        end

        it "should parameterize array IN conditions" do
            relation = RelationModel.where(name: ["Alice", "Bob"])
            n1ql, params = relation.send(:to_n1ql_with_params)
            expect(n1ql).to include("name IN $1")
            expect(params).to eq([["Alice", "Bob"]])
        end
    end

    describe "operators" do
        it "should query by gte and lte" do
            _m1 = RelationModel.create!(age: 10)
            m2 = RelationModel.create!(age: 20)
            m3 = RelationModel.create!(age: 30)
            _m4 = RelationModel.create!(age: 40)
            expect(RelationModel.where(age: {_lte: 30, _gt:10})).to match_array([m2, m3])
        end
    end

    describe "update_all" do
        it "should update matching documents" do
            m1 = RelationModel.create!(age: 10)
            m2 = RelationModel.create!(age: 20)
            m3 = RelationModel.create!(age: 30)
            m4 = RelationModel.create!(age: 40)
            RelationModel.where(age: {_lte: 30, _gt:10}).update_all(age: 50)
            expect(m1.reload.age).to eq(10)
            expect(m2.reload.age).to eq(50)
            expect(m3.reload.age).to eq(50)
            expect(m4.reload.age).to eq(40)
        end

        it "should update nested attributes with a for clause (when hash style)" do
            m1 = RelationModel.create!(age: 10, children: [NestedRelationModel.new(age: 10, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])
            m2 = RelationModel.create!(age: 20, children: [NestedRelationModel.new(age: 15, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])
            m3 = RelationModel.create!(age: 20, children: [NestedRelationModel.new(age: 10, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])
            
            RelationModel.where(age: 20).update_all(child: {age: 50, _for: :children, _when: {child: {name: "Tom"}}})
            
            expect(m1.reload.children.map(&:age)).to eq([10, 20])
            expect(m2.reload.children.map(&:age)).to eq([50, 20])
            expect(m3.reload.children.map(&:age)).to eq([50, 20])
        end

        it "should update nested attributes with a for clause (when path style)" do
            m1 = RelationModel.create!(age: 10, children: [NestedRelationModel.new(age: 10, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])
            m2 = RelationModel.create!(age: 20, children: [NestedRelationModel.new(age: 15, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])
            m3 = RelationModel.create!(age: 20, children: [NestedRelationModel.new(age: 10, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])
            
            RelationModel.where(age: 20).update_all(child: {age: 50, _for: :children, _when: {'child.name': "Tom"}})
            
            expect(m1.reload.children.map(&:age)).to eq([10, 20])
            expect(m2.reload.children.map(&:age)).to eq([50, 20])
            expect(m3.reload.children.map(&:age)).to eq([50, 20])
        end

        it "should update nested hash attributes with string values" do
            m1 = RelationModel.create!(age: 10, children: [NestedRelationModel.new(age: 10, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])
            m2 = RelationModel.create!(age: 20, children: [NestedRelationModel.new(age: 15, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])

            RelationModel.where(age: 20).update_all(child: {name: "Updated", _for: :children, _when: {child: {name: "Tom"}}})

            expect(m1.reload.children.map(&:name)).to eq(["Tom", "Jerry"])
            expect(m2.reload.children.map(&:name)).to eq(["Updated", "Jerry"])
        end

        it "should update nested hash attributes with nil values" do
            m1 = RelationModel.create!(age: 20, children: [NestedRelationModel.new(age: 10, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])

            RelationModel.where(age: 20).update_all(child: {name: nil, _for: :children, _when: {child: {name: "Tom"}}})

            expect(m1.reload.children.map(&:name)).to eq([nil, "Jerry"])
        end

        it "should properly quote string values containing special characters in hash updates" do
            m1 = RelationModel.create!(age: 20, children: [NestedRelationModel.new(age: 10, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")])

            RelationModel.where(age: 20).update_all(child: {name: "it's a test", _for: :children, _when: {child: {name: "Tom"}}})

            expect(m1.reload.children.map(&:name)).to eq(["it's a test", "Jerry"])
        end

        it "should update nested attributes with a path in a for clause" do
            m1 = RelationModel.create!(
                pathelement: PathRelationModel.new(
                    pathelement: PathRelationModel.new(
                        children: [NestedRelationModel.new(age: 10, name: "Tom"), NestedRelationModel.new(age: 20, name: "Jerry")]
                    )
                )
            )

            RelationModel.update_all(child: {age: 50, _for: 'pathelement.pathelement.children', _when: {'child.name': "Tom"}})

            expect(m1.reload.pathelement.pathelement.children.map(&:age)).to eq([50, 20])
        end
    end

    describe "scopes" do
        it "should return block value" do
            RelationModel.create!(active: true)
            RelationModel.create!(active: false)
            count = RelationModel.active.scoping do
                RelationModel.count
            end
            expect(count).to eq 1
        end
        
        it "should chain scopes" do
            _m1 = RelationModel.create!(age: 10, active: true)
            _m2 = RelationModel.create!(age: 20, active: false)
            m3 = RelationModel.create!(age: 30, active: true)
            m4 = RelationModel.create!(age: 40, active: true)

            expect(RelationModel.all.adult.all.active.all).to match_array([m3, m4])
            expect(RelationModel.where(active: true).adult).to match_array([m3, m4])
        end

        it "should be scoped only in current thread" do
            m1 = RelationModel.create!(active: true)
            m2 = RelationModel.create!(active: false)
            RelationModel.active.scoping do
                expect(RelationModel.all).to match_array([m1])
                Thread.start do
                    expect(RelationModel.all).to match_array([m1, m2])
                end.join
            end
        end

        it "should propagate error" do
            expect{RelationModel.active.scoping do
                raise "error"
            end}.to raise_error(RuntimeError)
        end

        it "should not keep scope in case of error" do
            _m1 = RelationModel.create!(age: 10, active: true)
            _m2 = RelationModel.create!(age: 10, active: false)
            _m3 = RelationModel.create!(age: 30, active: true)
            _m3 = RelationModel.create!(age: 30, active: false)
            RelationModel.active.scoping do
                expect(RelationModel.count).to eq 2
                begin
                    RelationModel.adult.scoping do
                        raise "error"
                    end
                rescue RuntimeError                    
                end
                expect(RelationModel.count).to eq 2
            end
        end
    end

    it "should use adhoc: true by default (no prepared statement plan caching)" do
        expect(Couchbase::Options::Query).to receive(:new).with(hash_including(adhoc: true)).and_call_original
        RelationModel.where(active: true).ids
    end

    describe "adhoc option via with" do
        it "should return a relation when calling with(adhoc:)" do
            expect(RelationModel.all.with(adhoc: false)).to be_a(CouchbaseOrm::Relation::CouchbaseOrm_Relation)
        end

        it "should pass adhoc: false to query options when set on the relation" do
            expect(Couchbase::Options::Query).to receive(:new).with(hash_including(adhoc: false)).and_call_original
            RelationModel.where(active: true).with(adhoc: false).ids
        end

        it "should override N1ql.config adhoc when set on the relation" do
            default_config = CouchbaseOrm::N1ql.config
            CouchbaseOrm::N1ql.config(adhoc: false)
            expect(Couchbase::Options::Query).to receive(:new).with(hash_including(adhoc: true)).and_call_original
            RelationModel.where(active: true).with(adhoc: true).ids
        ensure
            CouchbaseOrm::N1ql.config(default_config)
        end

        it "should be chainable with other relation methods" do
            m1 = RelationModel.create!(active: true, age: 10)
            _m2 = RelationModel.create!(active: false, age: 20)
            expect(Couchbase::Options::Query).to receive(:new).with(hash_including(adhoc: false)).and_call_original
            result = RelationModel.where(active: true).order(:age).with(adhoc: false).to_a
            expect(result).to match_array([m1])
        end
    end

    describe "query execution seam" do
        let(:relation) { RelationModel.where(active: true).order(age: :asc).with(adhoc: false, client_context_id: "relation-seam-spec") }

        before do
            @young = RelationModel.create!(active: true, age: 10)
            @old = RelationModel.create!(active: true, age: 30)
            RelationModel.create!(active: false, age: 20)
        end

        {
            ids: ->(r) { r.ids },
            first: ->(r) { r.first },
            last: ->(r) { r.last },
            count: ->(r) { r.count },
            empty?: ->(r) { r.empty? },
            to_a: ->(r) { r.to_a },
            update_all: ->(r) { r.update_all(name: "touched") },
        }.each do |terminal, call|
            it "routes #{terminal} through #execute with the relation's query options" do
                expect_any_instance_of(CouchbaseOrm::Relation::CouchbaseOrm_Relation).to receive(:execute).once.and_call_original
                expect(Couchbase::Options::Query).to receive(:new)
                    .with(hash_including(adhoc: false, client_context_id: "relation-seam-spec", scan_consistency: :request_plus))
                    .once.and_call_original
                call.call(relation)
            end
        end

        it "returns the first and last records" do
            expect(relation.first).to eq @young
            expect(relation.last).to eq @old
        end

        it "builds the same statement with inlined values or positional parameters" do
            inlined = relation.to_n1ql
            parameterized, params = relation.send(:to_n1ql_with_params)
            expect(params).to eq([true])
            expect(parameterized.sub("$1", "true")).to eq(inlined)
        end
    end
end
