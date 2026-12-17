# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageEntries::Path do
  let(:project) { create(:namespace_project) }

  describe '.parse' do
    it { expect(described_class.parse('')).to be_root }
    it { expect(described_class.parse('/')).to be_root }
    it { expect(described_class.parse('/a/b.pdf').segments).to eq(%w[a b.pdf]) }
    it { expect(described_class.parse('a/b.pdf').to_s).to eq('/a/b.pdf') }
    it { expect(described_class.parse('/a/b/')).to be_directory }
    it { expect(described_class.parse('/a/b')).not_to be_directory }

    %w[/a//b /a/../b ./a /a/. //].each do |invalid|
      it("rejects #{invalid}") { expect(described_class.parse(invalid)).to be_nil }
    end
  end

  describe '#ensure_folder and #find_folder' do
    it 'creates missing folders once' do
      path = described_class.parse('/a/b/c')

      expect { path.ensure_folder(project, created_by: nil) }.to change { StorageFolder.count }.by(3)
      expect { path.ensure_folder(project, created_by: nil) }.not_to change { StorageFolder.count }
      expect(path.find_folder(project).path).to eq('/a/b/c')
    end

    it 'stops at a file in the way' do
      create(:storage_object, :committed, project: project, file_name: 'a')

      expect(described_class.parse('/a/b').ensure_folder(project, created_by: nil)).to eq(:file)
    end

    it { expect(described_class.parse('/missing').find_folder(project)).to eq(:missing) }
    it { expect(described_class.parse('/').find_folder(project)).to be_nil }
  end

  describe '#find_entry' do
    let(:folder) { create(:storage_folder, project: project, name: 'docs') }
    let!(:file) { create(:storage_object, :committed, project: project, folder: folder, file_name: 'a.pdf') }

    before { create(:storage_object, project: project, folder: folder, file_name: 'pending.pdf') }

    it { expect(described_class.parse('/docs/a.pdf').find_entry(project)).to eq(file) }
    it { expect(described_class.parse('/docs').find_entry(project)).to eq(folder) }
    it { expect(described_class.parse('/docs/a.pdf/').find_entry(project)).to be_nil }
    it { expect(described_class.parse('/docs/pending.pdf').find_entry(project)).to be_nil }
    it { expect(described_class.parse('/nope/a.pdf').find_entry(project)).to be_nil }
  end
end
