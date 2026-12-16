# frozen_string_literal: true

require 'spec_helper'

describe Puppet::Type.type(:patch_package) do
  let(:catalog) { Puppet::Resource::Catalog.new }
  let(:params) { { name: 'bash', patch_window: 'Patching as Code - Patch Window', chocolatey: false } }
  let(:resource) { described_class.new(params.merge(catalog: catalog)) }

  # The default package provider depends on the OS running the specs (the
  # Windows one cannot do ensure => latest), so pin one that can.
  before do
    allow(Puppet::Type.type(:package)).to receive(:defaultprovider).and_return(Puppet::Type.type(:package).provider(:apt))
  end

  def add_package(attrs)
    pkg = Puppet::Type.type(:package).new(attrs)
    catalog.add_resource(pkg)
    pkg
  end

  describe 'validation' do
    it 'accepts a complete set of parameters' do
      expect { described_class.new(params) }.not_to raise_error
    end

    it 'raises when patch_window is missing' do
      expect { described_class.new(name: 'bash', chocolatey: false) }
        .to raise_error(Puppet::Error, %r{Required parameter missing: patch_window})
    end

    it 'raises when chocolatey is missing' do
      expect { described_class.new(name: 'bash', patch_window: 'w') }
        .to raise_error(Puppet::Error, %r{Required parameter missing: chocolatey})
    end
  end

  describe '#eval_generate' do
    context 'when the package is not in the catalog' do
      it 'generates a package resource ensured latest' do
        generated = resource.eval_generate
        expect(generated.size).to eq(1)
        expect(generated.first.type).to eq(:package)
        expect(generated.first[:name]).to eq('bash')
        expect(generated.first[:ensure]).to eq(:latest)
        expect(generated.first[:schedule]).to eq('Patching as Code - Patch Window')
        expect(generated.first[:before].map(&:to_s)).to eq(['Anchor[patching_as_code::patchday::end]'])
      end

      it 'does not force a provider for non-Chocolatey packages' do
        expect(resource.eval_generate.first.original_parameters).not_to have_key(:provider)
      end

      context 'with chocolatey => true' do
        let(:params) { super().merge(chocolatey: true) }

        # The chocolatey provider ships in puppetlabs-chocolatey, which is not a
        # dependency of this module, so only check what is requested of it.
        it 'requests the chocolatey provider' do
          allow(Puppet::Type.type(:package)).to receive(:new).and_return(instance_double(Puppet::Type))
          expect(resource.eval_generate.size).to eq(1)
          expect(Puppet::Type.type(:package)).to have_received(:new).with(hash_including(name: 'bash', ensure: 'latest', provider: 'chocolatey'))
        end
      end
    end

    context 'when the package is in the catalog' do
      before { add_package(name: 'bash', ensure: 'present') }

      it { expect(resource.eval_generate).to eq([]) }
    end

    context 'when another package is in the catalog' do
      before { add_package(name: 'zsh', ensure: 'present') }

      it { expect(resource.eval_generate.size).to eq(1) }
    end

    context 'when the catalog package has a different title than its name' do
      before { add_package(title: 'bash-package', name: 'bash', ensure: 'present') }

      it 'matches on the package name, not the title' do
        expect(resource.eval_generate).to eq([])
      end
    end

    context 'when a catalog package is titled like the package but has another name' do
      before { add_package(title: 'bash', name: 'zsh', ensure: 'present') }

      it 'does not treat it as the package' do
        expect(resource.eval_generate.size).to eq(1)
      end
    end
  end

  describe '#pre_run_check' do
    %w[present installed latest].each do |state|
      context "when the catalog package is ensure => #{state}" do
        let!(:pkg) { add_package(name: 'bash', ensure: state) }

        it 'switches it to latest and attaches the patch window' do
          resource.pre_run_check
          expect(pkg[:ensure]).to eq(:latest)
          expect(pkg[:schedule]).to eq('Patching as Code - Patch Window')
        end

        it 'orders it before the patchday end anchor and requires the cache clean' do
          resource.pre_run_check
          expect(pkg[:before].map(&:to_s)).to include('Anchor[patching_as_code::patchday::end]')
          expect(pkg[:require].map(&:to_s)).to include('Exec[Patching as Code - Clean Cache]')
        end
      end
    end

    context 'when the catalog package already has before and require values' do
      let!(:pkg) { add_package(name: 'bash', ensure: 'present', before: 'Exec[after]', require: 'Exec[prereq]') }

      before { resource.pre_run_check }

      it 'appends to the existing before' do
        expect(pkg[:before].map(&:to_s)).to eq(['Exec[after]', 'Anchor[patching_as_code::patchday::end]'])
      end

      it 'appends to the existing require' do
        expect(pkg[:require].map(&:to_s)).to eq(['Exec[prereq]', 'Exec[Patching as Code - Clean Cache]'])
      end
    end

    context 'when the catalog package has a different title than its name' do
      let!(:pkg) { add_package(title: 'bash-package', name: 'bash', ensure: 'present') }

      it 'finds it by name and updates it' do
        resource.pre_run_check
        expect(pkg[:ensure]).to eq(:latest)
        expect(pkg[:schedule]).to eq('Patching as Code - Patch Window')
      end
    end

    context 'with chocolatey => true and the package in the catalog' do
      let(:params) { super().merge(chocolatey: true) }
      let!(:pkg) { add_package(name: 'bash', ensure: 'present', require: 'Exec[prereq]') }

      # The chocolatey provider ships in puppetlabs-chocolatey, which is not a
      # dependency of this module, so it cannot be assigned to a real package.
      # Record the assignment instead of performing it.
      before do
        allow(pkg).to receive(:[]=).and_call_original
        allow(pkg).to receive(:[]=).with('provider', 'chocolatey')
        resource.pre_run_check
      end

      it 'switches the package to the chocolatey provider' do
        expect(pkg).to have_received(:[]=).with('provider', 'chocolatey')
      end

      it 'switches it to latest and attaches the patch window' do
        expect(pkg[:ensure]).to eq(:latest)
        expect(pkg[:schedule]).to eq('Patching as Code - Patch Window')
        expect(pkg[:before].map(&:to_s)).to include('Anchor[patching_as_code::patchday::end]')
      end

      it 'does not require the cache clean exec, which is not used with Chocolatey' do
        expect(pkg[:require].map(&:to_s)).to eq(['Exec[prereq]'])
      end
    end

    context 'with chocolatey => true and no existing require' do
      let(:params) { super().merge(chocolatey: true) }
      let!(:pkg) { add_package(name: 'bash', ensure: 'present') }

      before do
        allow(pkg).to receive(:[]=).and_call_original
        allow(pkg).to receive(:[]=).with('provider', 'chocolatey')
        resource.pre_run_check
      end

      it 'adds no require' do
        expect(pkg[:require]).to be_nil.or be_empty
      end
    end

    context 'when the catalog package pins a version' do
      let!(:pkg) { add_package(name: 'bash', ensure: '5.1-2') }

      it 'leaves the package alone' do
        resource.pre_run_check
        expect(pkg[:ensure]).to eq('5.1-2')
        expect(pkg[:schedule]).to be_nil
      end
    end

    context 'when the catalog package is absent' do
      let!(:pkg) { add_package(name: 'bash', ensure: 'absent') }

      it 'leaves the package alone' do
        resource.pre_run_check
        expect(pkg[:ensure]).to eq(:absent)
      end
    end

    context 'when the package is not in the catalog' do
      it 'does not change the catalog' do
        expect { resource.pre_run_check }.not_to(change { catalog.resources.size })
      end
    end
  end
end
