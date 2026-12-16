# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'fileutils'

describe 'patch_unsafe_process_active fact' do
  subject(:value) { Facter.fact(:patch_unsafe_process_active).value }

  let(:confdir) { Dir.mktmpdir('patching_as_code_conf') }
  let(:kernel) { 'Linux' }
  # Canned output of the process listings the fact shells out to
  let(:process_listings) do
    {
      'ps -Ao comm' => "COMMAND\nsystemd\nsshd\nrsync\n",
      'ps -Ao cmd' => "CMD\n/usr/sbin/sshd -D\n/usr/bin/pg_dump --verbose mydb\n",
      'wmic path win32_process get Caption' => "Caption\r\nsvchost.exe\r\nsshd.exe\r\nrsync.exe\r\n",
      'wmic path win32_process get Commandline' =>
        "CommandLine\r\nC:\\Windows\\system32\\svchost.exe -k netsvcs\r\nC:\\Tools\\backup.exe --nightly\r\n",
    }
  end

  def config_file
    File.join(confdir, 'patching_unsafe_processes')
  end

  before do
    load_fact('patch_unsafe_process_active', kernel: kernel)
    allow(Facter).to receive(:value).and_call_original
    allow(Facter).to receive(:value).with(:kernel).and_return(kernel)
    allow(Puppet.settings).to receive(:[]).and_call_original
    allow(Puppet.settings).to receive(:[]).with('confdir').and_return(confdir)
    # process_running shells out with backticks; answer from the canned output
    # (an unexpected command raises KeyError, failing the example).
    # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Facter::Util::Resolution).to receive(:`) do |_res, cmd|
      process_listings.fetch(cmd)
    end
    # rubocop:enable RSpec/AnyInstance
  end

  after do
    Facter.clear
    FileUtils.remove_entry(confdir)
  end

  context 'without a config file' do
    it { is_expected.to be false }
  end

  context 'with a config file' do
    before { File.write(config_file, contents) }

    context 'when a listed process is running' do
      let(:contents) { "rsync\n" }

      it { is_expected.to be true }
    end

    context 'when the process name differs in case' do
      let(:contents) { "RSYNC\n" }

      it { is_expected.to be true }
    end

    context 'when no listed process is running' do
      let(:contents) { "backupd\nmysqldump\n" }

      it { is_expected.to be false }
    end

    context 'when only comments and blank lines are present' do
      let(:contents) { "# rsync\n\n# sshd\n" }

      it { is_expected.to be false }
    end

    context 'with a {full} entry that matches a command line' do
      let(:contents) { "{full}pg_dump --verbose\n" }

      it { is_expected.to be true }
    end

    context 'with a {full} entry that matches no command line' do
      let(:contents) { "{full}pg_restore\n" }

      it { is_expected.to be false }
    end

    context 'when a later line matches' do
      let(:contents) { "# comment\nbackupd\nsshd\n" }

      it { is_expected.to be true }
    end
  end

  context 'on Windows' do
    let(:kernel) { 'windows' }

    before { File.write(config_file, contents) }

    context 'when a listed process is running (matched against the Caption)' do
      let(:contents) { "rsync.exe\n" }

      it { is_expected.to be true }
    end

    context 'when the process name differs in case' do
      let(:contents) { "RSYNC.EXE\n" }

      it { is_expected.to be true }
    end

    context 'when no listed process is running' do
      let(:contents) { "backupd.exe\n" }

      it { is_expected.to be false }
    end

    context 'with a {full} entry that matches a command line' do
      let(:contents) { "{full}backup.exe --nightly\n" }

      it { is_expected.to be true }
    end

    context 'with a {full} entry that matches no command line' do
      let(:contents) { "{full}restore.exe\n" }

      it { is_expected.to be false }
    end

    # Command-line arguments only exist in the Commandline listing, so the
    # same text without {full} (checked against Caption) does not match.
    context 'with command-line text but without {full}' do
      let(:contents) { "backup.exe --nightly\n" }

      it { is_expected.to be false }
    end

    # A bare process name is only in the Caption listing, so with {full}
    # (checked against Commandline) it does not match.
    context 'with a {full} entry for text that is only in the Caption' do
      let(:contents) { "{full}rsync.exe\n" }

      it { is_expected.to be false }
    end
  end
end
