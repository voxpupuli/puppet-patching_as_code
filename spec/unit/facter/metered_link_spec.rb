# frozen_string_literal: true

require 'spec_helper'

describe 'metered_link fact' do
  subject(:value) { Facter.fact(:metered_link).value }

  let(:kernel) { 'windows' }
  let(:script_output) { 'false' }

  before do
    load_fact('metered_link', kernel: kernel)
    allow(Facter::Core::Execution).to receive(:execute).and_return(script_output)
  end

  after { Facter.clear }

  describe 'the checker script' do
    let(:script) { File.expand_path('../../../lib/patching_as_code/metered_link.ps1', __dir__) }

    it 'exists' do
      expect(File).to exist(script)
    end

    it 'is run with PowerShell using -File and the script name' do
      value
      expect(Facter::Core::Execution).to have_received(:execute).with(%r{powershell\.exe .* -File .*metered_link\.ps1\z})
    end
  end

  context 'when the script prints true' do
    let(:script_output) { 'true' }

    it { is_expected.to be true }
  end

  context 'when the script prints false' do
    it { is_expected.to be false }
  end

  context 'when the script prints anything else' do
    let(:script_output) { 'unexpected' }

    it { is_expected.to be false }
  end

  context 'when the script prints nothing' do
    let(:script_output) { '' }

    it { is_expected.to be false }
  end

  context 'on a non-Windows kernel' do
    let(:kernel) { 'Linux' }

    it { is_expected.to be_nil }
  end
end
