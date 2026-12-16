# frozen_string_literal: true

require 'spec_helper'

describe 'patching_as_code_choco fact' do
  subject(:value) { Facter.fact(:patching_as_code_choco).value }

  let(:choco_output) do
    [
      'git|2.40.0|2.43.0|false',
      'git.install|2.40.0|2.43.0|false',
      'nodejs|18.0.0|20.0.0|true',
      'nodejs.install|18.0.0|20.0.0|false',
      '7zip|22.0|23.0|false',
    ].join("\n")
  end
  let(:config) { { 'patch_choco' => true } }

  before do
    load_fact('patching_as_code_choco', kernel: 'windows')
    allow(Facter).to receive(:value).and_call_original
    allow(Facter).to receive(:value).with(:patching_as_code_config).and_return(config)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with('ProgramData', nil).and_return('C:\\ProgramData')
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with('C:\\ProgramData\\chocolatey\\bin\\choco.exe').and_return(true)
    allow(Facter::Core::Execution).to receive(:execute).and_return(choco_output)
  end

  after { Facter.clear }

  context 'with patch_choco enabled' do
    it 'lists outdated packages, excluding pinned packages and their sub-packages' do
      expect(value).to eq(
        'package_update_count' => 2,
        'packages' => %w[git 7zip],
        'pinned_packages' => ['nodejs'],
      )
    end

    it 'skips sub-packages of an already listed package' do
      expect(value['packages']).not_to include('git.install')
    end
  end

  context 'with patch_choco disabled' do
    let(:config) { { 'patch_choco' => false } }

    it 'returns empty results without running choco' do
      expect(value).to eq('package_update_count' => 0, 'packages' => [], 'pinned_packages' => [])
      expect(Facter::Core::Execution).not_to have_received(:execute)
    end
  end

  context 'when chocolatey is not installed' do
    before do
      allow(File).to receive(:exist?).with('C:\\ProgramData\\chocolatey\\bin\\choco.exe').and_return(false)
    end

    # Current behaviour: the fact assigns '' to its output and then calls
    # #each on it, which raises; Facter swallows the error and the fact is nil.
    it 'resolves to nil' do
      expect(value).to be_nil
    end
  end

  context 'on a non-Windows kernel' do
    before { load_fact('patching_as_code_choco', kernel: 'Linux') }

    it { is_expected.to be_nil }
  end
end
