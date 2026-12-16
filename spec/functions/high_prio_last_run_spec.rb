# frozen_string_literal: true

require 'spec_helper'

describe 'patching_as_code::high_prio_last_run' do
  # The function formats Time.now in the node's local time, without any zone
  # conversion. The stub returns a UTC Time, so this pins the 'YYYY-MM-DD HH:MM'
  # format rather than the timezone of the host running the specs.
  before { allow(Time).to receive(:now).and_return(Time.utc(2026, 12, 17, 4, 30, 15)) }

  context 'with valid input' do
    let(:result) { JSON.parse(subject.execute(['bash.x86_64'], ['git'])) }

    it 'returns JSON carrying the run time and installed patches' do
      expect(result).to eq(
        'last_run' => '2026-12-17 04:30',
        'patches_installed' => ['bash.x86_64'],
        'choco_patches_installed' => ['git'],
      )
    end

    it 'accepts empty arrays' do
      expect(JSON.parse(subject.execute([], []))).to include('patches_installed' => [], 'choco_patches_installed' => [])
    end
  end

  context 'with invalid input' do
    it { is_expected.to run.with_params.and_raise_error(ArgumentError) }
    it { is_expected.to run.with_params(['bash']).and_raise_error(ArgumentError) }
    it { is_expected.to run.with_params('bash', []).and_raise_error(ArgumentError) }
    it { is_expected.to run.with_params([], 'git').and_raise_error(ArgumentError) }
  end
end
