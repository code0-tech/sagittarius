# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageFolder do
  let(:project) { create(:namespace_project) }
  let(:root) { create(:storage_folder, project: project, name: 'a') }
  let(:child) { create(:storage_folder, project: project, parent: root, name: 'b') }
  let(:grandchild) { create(:storage_folder, project: project, parent: child, name: 'c') }

  describe 'validations' do
    ['', '.', '..', 'a/b', "a\0b", 'x' * 256].each do |name|
      it "rejects the name #{name.inspect}" do
        expect(build(:storage_folder, project: project, name: name)).not_to be_valid
      end
    end

    it 'accepts names with spaces, dots and unicode' do
      expect(build(:storage_folder, project: project, name: '.hidden Ordner ü 📁')).to be_valid
    end

    it 'rejects a name taken by a folder of the same parent' do
      root
      folder = build(:storage_folder, project: project, name: 'a')
      expect(folder).not_to be_valid
      expect(folder.errors.of_kind?(:name, :taken)).to be(true)
    end

    it 'rejects a name taken by a file of the same folder' do
      create(:storage_object, :committed, project: project, folder: root, file_name: 'b')
      folder = build(:storage_folder, project: project, parent: root, name: 'b')
      expect(folder).not_to be_valid
      expect(folder.errors.of_kind?(:name, :taken)).to be(true)
    end

    it 'allows the same name in another folder or project' do
      child
      expect(build(:storage_folder, project: project, name: 'b')).to be_valid
      expect(build(:storage_folder, name: 'a')).to be_valid
    end

    it 'rejects a parent of another project' do
      expect(build(:storage_folder, project: project, parent: create(:storage_folder))).not_to be_valid
    end

    it 'rejects moving a folder into its own subtree' do
      root.parent = grandchild
      expect(root).not_to be_valid
      expect(root.errors.of_kind?(:parent, :inclusion)).to be(true)
    end

    it 'rejects moving a folder into itself' do
      root.parent_id = root.id
      expect(root).not_to be_valid
    end
  end

  describe '#ancestors and #path' do
    it { expect(grandchild.ancestors).to eq([root, child]) }
    it { expect(root.ancestors).to eq([]) }
    it { expect(grandchild.path).to eq('/a/b/c') }
  end

  describe '#subtree_ids' do
    before { grandchild }

    it { expect(root.subtree_ids).to contain_exactly(root.id, child.id, grandchild.id) }
  end

  describe 'deleting' do
    it 'removes the subtree and the files in it' do
      file = create(:storage_object, project: project, folder: grandchild)
      root.destroy!

      expect(described_class.where(id: [child.id, grandchild.id])).to be_empty
      expect(StorageObject.exists?(file.id)).to be(false)
    end
  end
end
