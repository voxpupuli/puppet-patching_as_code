# frozen_string_literal: true

require 'spec_helper'

# The type adds a Reboot resource (puppetlabs-reboot) to the catalog, so make
# that type available from the fixtures. The fixtures are installed by the
# fixtures prep that `bundle exec rake spec` performs; when they are absent
# (e.g. a bare `rspec` run) the examples that need the Reboot type are skipped
# with a message instead of aborting the whole run at load time.
REBOOT_TYPE_FILE = File.expand_path('../../../fixtures/modules/reboot/lib/puppet/type/reboot.rb', __dir__)
require REBOOT_TYPE_FILE if File.exist?(REBOOT_TYPE_FILE)

# The scenarios below each need their own catalog fixtures.
# rubocop:disable RSpec/MultipleMemoizedHelpers
describe Puppet::Type.type(:reboot_if_pending) do
  let(:window) { 'Patching as Code - Patch Window' }
  let(:catalog) { Puppet::Resource::Catalog.new }
  let(:os) { 'Linux' }
  let(:resource) { described_class.new(name: 'reboot check', patch_window: window, os: os, catalog: catalog) }
  let(:exec_status) { instance_double(Process::Status, exitstatus: exit_code) }
  let(:exit_code) { 0 }

  def add_exec(title, tag)
    ex = Puppet::Type.type(:exec).new(title: title, command: '/bin/true', path: ['/bin'], tag: tag)
    catalog.add_resource(ex)
    ex
  end

  describe 'validation' do
    it 'accepts a complete set of parameters' do
      expect { described_class.new(name: 'x', patch_window: window, os: 'Linux') }.not_to raise_error
    end

    it 'raises when patch_window is missing' do
      expect { described_class.new(name: 'x', os: 'Linux') }
        .to raise_error(Puppet::Error, %r{Required parameter missing: patch_window})
    end

    it 'raises when os is missing' do
      expect { described_class.new(name: 'x', patch_window: window) }
        .to raise_error(Puppet::Error, %r{Required parameter missing: os})
    end
  end

  describe '#pre_run_check' do
    before do
      allow(Puppet::Util::Execution).to receive(:execute).and_return(exec_status)
    end

    context 'with an unsupported operating system' do
      let(:os) { 'Darwin' }

      it 'raises' do
        expect { resource.pre_run_check }.to raise_error(Puppet::Error, %r{Unsupported Operating System type: darwin})
      end
    end

    it 'has the checker scripts it runs' do
      %w[pending_reboot.sh pending_reboot.ps1].each do |script|
        expect(File).to exist(File.expand_path("../../../../lib/patching_as_code/#{script}", __dir__)), "missing #{script}"
      end
    end

    context 'on Linux' do
      it 'runs the shell checker through /bin/sh' do
        resource.pre_run_check
        expect(Puppet::Util::Execution).to have_received(:execute).with(%r{\A/bin/sh .*pending_reboot\.sh\z}, failonfail: false)
      end
    end

    context 'on Windows' do
      let(:os) { 'windows' }

      it 'runs the PowerShell checker' do
        resource.pre_run_check
        expect(Puppet::Util::Execution).to have_received(:execute).with(%r{powershell\.exe .*pending_reboot\.ps1\z}, failonfail: false)
      end
    end

    context 'when a reboot is pending (checker exits 0)' do
      let(:reboot_ref) { 'Reboot[Patching as Code - Pending OS reboot]' }
      let!(:pre_patch) { add_exec('pre', ['patching_as_code_pre_patching']) }
      let!(:post_patch) { add_exec('post', ['patching_as_code_post_patching']) }
      let!(:pre_reboot) { add_exec('prereboot', ['patching_as_code_pre_reboot']) }
      let!(:unrelated) { add_exec('other', ['something_else']) }
      # Tagged for two roles: pins the precedence of the type's if/elsif chain.
      let!(:pre_and_post) { add_exec('both', %w[patching_as_code_pre_patching patching_as_code_post_patching]) }
      let!(:post_and_reboot) { add_exec('postreboot', %w[patching_as_code_post_patching patching_as_code_pre_reboot]) }

      before do
        skip 'puppetlabs-reboot fixture is missing; run `bundle exec rake spec` (fixtures prep)' unless Puppet::Type.type(:reboot)

        pre_patch[:require] = 'Exec[other]'
        post_patch[:before] = 'Exec[other]'
        pre_reboot[:require] = 'Exec[other]'
        pre_reboot[:before] = 'Exec[post]'
        unrelated[:require] = 'Exec[pre]'
        unrelated[:before] = 'Exec[post]'
        pre_and_post[:before] = 'Exec[other]'
        post_and_reboot[:before] = 'Exec[other]'
        post_and_reboot[:require] = 'Exec[other]'
        resource.pre_run_check
      end

      it 'adds a Reboot resource that runs immediately inside the patch window' do
        reboot = catalog.resource('Reboot[Patching as Code - Pending OS reboot]')
        expect(reboot).not_to be_nil
        expect(reboot[:apply]).to eq(:immediately)
        expect(reboot[:schedule]).to eq(window)
        expect(reboot[:before].map(&:to_s)).to eq(['Anchor[patching_as_code::start]'])
      end

      it 'adds a Notify that notifies the Reboot' do
        notify = catalog.resource('Notify[Patching as Code - Performing Pending OS reboot before patching...]')
        expect(notify).not_to be_nil
        expect(notify[:notify].map(&:to_s)).to eq([reboot_ref])
      end

      # post_and_reboot is also tagged pre-reboot, but is classified as post-patching.
      it 'makes the Reboot require the pre-reboot execs' do
        reboot = catalog.resource(reboot_ref)
        expect(reboot[:require].map(&:to_s)).to eq([pre_reboot.to_s])
      end

      it 'makes the Notify require the pre-reboot execs and run before the start anchor' do
        notify = catalog.resource('Notify[Patching as Code - Performing Pending OS reboot before patching...]')
        expect(notify[:require].map(&:to_s)).to eq([pre_reboot.to_s])
        expect(notify[:before].map(&:to_s)).to eq(['Anchor[patching_as_code::start]'])
      end

      it 'makes pre-patching execs require the reboot' do
        expect(catalog.resource(pre_patch.to_s)[:require].map(&:to_s)).to include(reboot_ref)
      end

      it 'preserves an existing require on pre-patching execs when appending the reboot' do
        expect(catalog.resource(pre_patch.to_s)[:require].map(&:to_s)).to eq(['Exec[other]', reboot_ref])
      end

      it 'drops the before dependencies of post-patching execs' do
        expect(catalog.resource(post_patch.to_s)[:before]).to be_nil.or be_empty
      end

      it 'drops all dependencies of pre-reboot execs' do
        expect(catalog.resource(pre_reboot.to_s)[:require]).to be_nil.or be_empty
        expect(catalog.resource(pre_reboot.to_s)[:before]).to be_nil.or be_empty
      end

      it 'leaves the require and before of unrelated execs untouched' do
        expect(catalog.resource(unrelated.to_s)[:require].map(&:to_s)).to eq(['Exec[pre]'])
        expect(catalog.resource(unrelated.to_s)[:before].map(&:to_s)).to eq(['Exec[post]'])
      end

      # The type classifies with if / elsif, so pre_patching wins over
      # post_patching, which wins over pre_reboot.
      it 'treats an exec tagged pre-patching and post-patching as pre-patching only' do
        both = catalog.resource(pre_and_post.to_s)
        expect(both[:require].map(&:to_s)).to eq([reboot_ref])
        expect(both[:before].map(&:to_s)).to eq(['Exec[other]'])
      end

      it 'treats an exec tagged post-patching and pre-reboot as post-patching only' do
        both = catalog.resource(post_and_reboot.to_s)
        expect(both[:before]).to be_nil.or be_empty
        expect(both[:require].map(&:to_s)).to eq(['Exec[other]'])
      end
    end

    context 'when no reboot is pending (checker exits non-zero)' do
      let(:exit_code) { 1 }

      it 'does not change the catalog' do
        add_exec('pre', ['patching_as_code_pre_patching'])
        expect { resource.pre_run_check }.not_to(change { catalog.resources.size })
        expect(catalog.resource('Reboot[Patching as Code - Pending OS reboot]')).to be_nil
      end
    end
  end
end
# rubocop:enable RSpec/MultipleMemoizedHelpers
