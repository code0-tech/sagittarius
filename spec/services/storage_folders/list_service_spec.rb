# frozen_string_literal: true

require 'rails_helper'

RSpec.describe StorageFolders::ListService do
  subject(:service_response) do
    described_class.new(create_authentication(current_user), project: project, folder: folder, **options).execute
  end

  let(:current_user) { create(:user) }
  let(:project) { create(:namespace_project, namespace: current_user.ensure_namespace) }
  let(:docs) { create(:storage_folder, project: project, name: 'docs') }
  let(:archive) { create(:storage_folder, project: project, parent: docs, name: 'archive') }
  let(:folder) { nil }
  let(:options) { {} }
  let(:payload) { service_response.payload }

  let!(:root_file) { create(:storage_object, :committed, project: project, file_name: 'readme.md') }
  let!(:docs_pdf) { create(:storage_object, :committed, project: project, folder: docs, file_name: 'a.pdf') }
  let!(:docs_txt) { create(:storage_object, :committed, project: project, folder: docs, file_name: 'b.txt') }
  let!(:archive_pdf) { create(:storage_object, :committed, project: project, folder: archive, file_name: 'c.pdf') }

  before { create(:storage_object, project: project, folder: docs, file_name: 'pending.pdf') }

  it 'lists the root' do
    expect(payload[:files]).to eq([root_file])
    expect(payload[:folders]).to eq([docs])
    expect(payload[:next_cursor]).to be_nil
  end

  it 'omits expired files before cleanup runs' do
    root_file.update!(expires_at: 1.minute.ago)
    expect(payload[:files]).to be_empty
  end

  context 'with a folder' do
    let(:folder) { docs }

    it 'lists only committed files and direct subfolders' do
      expect(payload[:files]).to eq([docs_pdf, docs_txt])
      expect(payload[:folders]).to eq([archive])
    end
  end

  context 'when recursive' do
    let(:folder) { docs }
    let(:options) { { recursive: true } }

    it 'lists everything below' do
      expect(payload[:files]).to eq([docs_pdf, docs_txt, archive_pdf])
      expect(payload[:folders]).to eq([archive])
      expect(payload[:paths][archive.id]).to eq('/docs/archive')
    end
  end

  context 'with a pattern' do
    let(:options) { { recursive: true, pattern: '*.pdf' } }

    it { expect(payload[:files]).to eq([docs_pdf, archive_pdf]) }
  end

  {
    'a.*' => %w[a.pdf], '?.txt' => %w[b.txt], '[ab].*' => %w[a.pdf b.txt], '[!a]*' => %w[b.txt c.pdf readme.md],
    'a.pdf' => %w[a.pdf], '*' => %w[readme.md a.pdf b.txt c.pdf]
  }.each do |glob, names|
    context "with the pattern #{glob}" do
      let(:options) { { recursive: true, pattern: glob } }

      it { expect(payload[:files].map(&:file_name)).to match_array(names) }
    end
  end

  it 'treats regex characters in patterns literally' do
    create(:storage_object, :committed, project: project, file_name: 'x+(1).csv')
    expect(described_class.new(create_authentication(current_user), project: project, pattern: 'x+(1).*')
                          .execute.payload[:files].map(&:file_name)).to eq(['x+(1).csv'])
  end

  context 'when paging' do
    let(:options) { { recursive: true, limit: 2 } }

    it 'returns pages with cursors and folders only on the first page' do
      second = described_class.new(create_authentication(current_user), project: project, recursive: true, limit: 2,
                                                                        cursor: payload[:next_cursor]).execute.payload

      expect(payload[:files]).to eq([root_file, docs_pdf])
      expect(second[:files]).to eq([docs_txt, archive_pdf])
      expect(second[:next_cursor]).to be_nil
      expect(second[:folders]).to eq([])
    end
  end

  context 'with an invalid cursor' do
    let(:options) { { cursor: 'nope' } }

    it { expect(service_response.payload[:error_code]).to eq(:invalid_cursor) }
  end

  context 'without access' do
    let(:project) { create(:namespace_project) }
    let(:current_user) { create(:user) }

    it { expect(service_response.payload[:error_code]).to eq(:project_not_found) }
  end
end
