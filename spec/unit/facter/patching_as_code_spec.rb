# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'fileutils'
require 'json'

describe 'patching_as_code fact' do
  subject(:value) { Facter.fact(:patching_as_code).value }

  # The fact reads "#{puppet_vardir}/../../patching_as_code", so build a
  # vardir two levels below the temporary root.
  let(:root) { Dir.mktmpdir('patching_as_code_fact') }
  let(:vardir) { File.join(root, 'puppet', 'cache') }
  let(:state_dir) { File.join(root, 'patching_as_code') }
  let(:old_dir) { File.join(root, 'pe_patch') }
  let(:defaults) do
    {
      'last_patch_run' => '',
      'days_since_last_patch_run' => 0,
      'patches_installed_on_last_run' => [],
      'choco_patches_installed_on_last_run' => [],
      'last_high_prio_patch_run' => '',
      'days_since_last_high_prio_patch_run' => 0,
      'patches_installed_on_last_high_prio_run' => [],
      'choco_patches_installed_on_last_high_prio_run' => [],
    }
  end

  def write_state(dir, name, content)
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, name), content.is_a?(String) ? content : JSON.generate(content))
  end

  before do
    FileUtils.mkdir_p(vardir)
    load_fact('patching_as_code', kernel: 'Linux')
    allow(Facter).to receive(:value).and_call_original
    allow(Facter).to receive(:value).with(:puppet_vardir).and_return(vardir)
    allow(DateTime).to receive(:now).and_return(DateTime.new(2026, 12, 17, 12, 0, 0))
  end

  after do
    Facter.clear
    FileUtils.remove_entry(root)
  end

  context 'with no state files' do
    it { is_expected.to eq(defaults) }
  end

  context 'with a last_run file' do
    before do
      write_state(state_dir, 'last_run',
                  'last_run' => '2026-12-10 04:30', 'patches_installed' => ['bash'], 'choco_patches_installed' => ['git'])
    end

    it 'reports the run, the packages and the days since' do
      expect(value).to include(
        'last_patch_run' => '2026-12-10 04:30',
        'days_since_last_patch_run' => 7,
        'patches_installed_on_last_run' => ['bash'],
        'choco_patches_installed_on_last_run' => ['git'],
      )
    end

    it 'keeps the high priority values at their defaults' do
      expect(value).to include(
        'last_high_prio_patch_run' => '',
        'days_since_last_high_prio_patch_run' => 0,
        'patches_installed_on_last_high_prio_run' => [],
        'choco_patches_installed_on_last_high_prio_run' => [],
      )
    end
  end

  context 'with a high_prio_last_run file' do
    before do
      write_state(state_dir, 'high_prio_last_run',
                  'last_run' => '2026-12-16 23:59', 'patches_installed' => ['openssl'], 'choco_patches_installed' => [])
    end

    it 'reports the high priority run' do
      expect(value).to include(
        'last_high_prio_patch_run' => '2026-12-16 23:59',
        'days_since_last_high_prio_patch_run' => 1,
        'patches_installed_on_last_high_prio_run' => ['openssl'],
        'choco_patches_installed_on_last_high_prio_run' => [],
        'last_patch_run' => '',
      )
    end
  end

  context 'with corrupt JSON' do
    before { write_state(state_dir, 'last_run', '{not json') }

    it { is_expected.to eq(defaults) }
  end

  context 'with a last_run file that lacks a valid timestamp' do
    before { write_state(state_dir, 'last_run', 'patches_installed' => []) }

    it { is_expected.to eq(defaults) }
  end

  context 'with the file in the old pe_patch location' do
    before do
      write_state(old_dir, 'patching_as_code_last_run',
                  'last_run' => '2026-12-15 01:00', 'patches_installed' => ['curl'], 'choco_patches_installed' => [])
    end

    it 'migrates the file and reports its contents' do
      expect(value).to include('last_patch_run' => '2026-12-15 01:00', 'patches_installed_on_last_run' => ['curl'])
      expect(File).to exist(File.join(state_dir, 'last_run'))
      expect(File).not_to exist(File.join(old_dir, 'patching_as_code_last_run'))
    end
  end
end
