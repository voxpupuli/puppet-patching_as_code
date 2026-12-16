# frozen_string_literal: true

require 'spec_helper'

# 2026-12-17 is the 3rd Thursday of December 2026 (2026-12-10 is the 2nd).
describe 'patching_as_code' do
  let(:pre_condition) { OS_PATCHING_STUB }
  let(:params) { { patch_group: 'always' } }

  platforms = {
    'RedHat' => { facts: -> { PatchingFacts.redhat }, family: 'linux', os: 'linux', updates: ['bash.x86_64', 'openssl.x86_64', 'glibc'] },
    'Debian' => { facts: -> { PatchingFacts.debian }, family: 'linux', os: 'linux', updates: ['bash.x86_64', 'openssl.x86_64', 'glibc'] },
    'Windows' => { facts: -> { PatchingFacts.windows }, family: 'windows', os: 'windows', updates: %w[KB5001 KB5002] },
  }

  platforms.each do |name, platform|
    context "on #{name}" do
      let(:facts) { platform[:facts].call }

      context 'with patch_group always' do
        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_class("patching_as_code::#{platform[:family]}::patchday").with_updates(platform[:updates]) }
        it { is_expected.to contain_schedule('Patching as Code - Patch Window').with_range('00:00 - 23:59').with_repeat(1440) }
        it { is_expected.to contain_anchor('patching_as_code::start') }
        it { is_expected.to contain_anchor('patching_as_code::post') }
        it { is_expected.to contain_file('patching_configuration.json') }
        it { is_expected.to contain_class('os_patching').with_patch_window('always') }
        it { is_expected.to contain_reboot_if_pending('Patching as Code').with_os(platform[:os]) }
      end

      context 'with patch_group never' do
        let(:params) { { patch_group: 'never' } }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.to contain_schedule('Patching as Code - Patch Window').with_period('never') }
        it { is_expected.not_to contain_class("patching_as_code::#{platform[:family]}::patchday") }
        it { is_expected.not_to contain_reboot_if_pending('Patching as Code') }
      end

      context 'with enable_patching false' do
        let(:params) { { patch_group: 'always', enable_patching: false } }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.not_to contain_class("patching_as_code::#{platform[:family]}::patchday") }
        it { is_expected.not_to contain_reboot_if_pending('Patching as Code') }
      end

      context 'when a metered link is active' do
        let(:facts) { super().merge(metered_link: true) }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.not_to contain_class("patching_as_code::#{platform[:family]}::patchday") }
      end

      context 'when a metered link is active and patch_on_metered_links is true' do
        let(:facts) { super().merge(metered_link: true) }
        let(:params) { { patch_group: 'always', patch_on_metered_links: true } }

        it { is_expected.to contain_class("patching_as_code::#{platform[:family]}::patchday") }
      end

      context 'when an unsafe process is active' do
        let(:facts) { super().merge(patch_unsafe_process_active: true) }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.not_to contain_class("patching_as_code::#{platform[:family]}::patchday") }
      end

      context 'with a blocklist' do
        let(:params) { { patch_group: 'always', blocklist: [platform[:updates].first] } }

        it { is_expected.to contain_class("patching_as_code::#{platform[:family]}::patchday").with_updates(platform[:updates][1..]) }
      end

      context 'with an allowlist' do
        let(:params) { { patch_group: 'always', allowlist: [platform[:updates].last] } }

        it { is_expected.to contain_class("patching_as_code::#{platform[:family]}::patchday").with_updates([platform[:updates].last]) }
      end

      context 'with no updates available' do
        let(:facts) { super().merge(os_patching: { 'package_updates' => [], 'security_package_updates' => [], 'missing_update_kbs' => [], 'missing_security_kbs' => [] }) }

        it { is_expected.to compile.with_all_deps }
        it { is_expected.not_to contain_class("patching_as_code::#{platform[:family]}::patchday") }
      end
    end
  end

  context 'on RedHat' do
    let(:facts) { PatchingFacts.redhat }

    it { is_expected.to contain_package('yum-utils') }

    context 'with security_only' do
      let(:params) { { patch_group: 'always', security_only: true } }

      it { is_expected.to contain_class('patching_as_code::linux::patchday').with_updates(['openssl.x86_64']) }
    end
  end

  context 'on Debian' do
    let(:facts) { PatchingFacts.debian }

    it { is_expected.not_to contain_package('yum-utils') }
  end

  context 'on Windows with security_only' do
    let(:facts) { PatchingFacts.windows }
    let(:params) { { patch_group: 'always', security_only: true } }

    it { is_expected.to contain_class('patching_as_code::windows::patchday').with_updates(['KB5002']) }

    context 'when no security updates are missing' do
      let(:facts) { PatchingFacts.windows(os_patching: { 'missing_update_kbs' => ['KB5001'], 'missing_security_kbs' => [] }) }

      it { is_expected.to contain_class('patching_as_code::windows::patchday').with_updates(['KB5001']) }
    end
  end

  context 'with patch groups on a schedule' do
    let(:facts) { PatchingFacts.redhat }
    let(:params) { { patch_group: 'testing' } } # Thursday, 2nd week

    # rspec-puppet caches catalogs by facts and params, not by the frozen clock,
    # so every frozen date also gets its own (unused) fact to keep them apart.
    context 'on the patch day' do
      let(:facts) { super().merge(frozen_date: '2026-12-10') }

      before { freeze_puppet_time('2026-12-10 12:00:00') }

      it { is_expected.to compile.with_all_deps }
      it { is_expected.to contain_class('patching_as_code::linux::patchday').with_updates(['bash.x86_64', 'openssl.x86_64', 'glibc']) }
      it { is_expected.to contain_schedule('Patching as Code - Patch Window').with_range('07:00 - 09:00').with_repeat(4) }
    end

    context 'off the patch day' do
      let(:facts) { super().merge(frozen_date: '2026-12-17') }

      before { freeze_puppet_time('2026-12-17 12:00:00') }

      it { is_expected.to compile.with_all_deps }
      it { is_expected.not_to contain_class('patching_as_code::linux::patchday') }
      # process_patch_groups only declares the window on the group's patch day.
      it { is_expected.not_to contain_schedule('Patching as Code - Patch Window') }
    end

    context 'with a list of patch groups where one is active' do
      let(:params) { { patch_group: %w[testing early] } }
      let(:facts) { super().merge(frozen_date: '2026-12-10') }

      before { freeze_puppet_time('2026-12-10 12:00:00') }

      it { is_expected.to contain_class('patching_as_code::linux::patchday') }
      it { is_expected.to contain_class('os_patching').with_patch_window('testing early') }
    end
  end

  context 'with a high priority patch group' do
    let(:facts) { PatchingFacts.redhat }
    let(:hp_window) { 'Patching as Code - High Priority Patch Window' }
    let(:base_params) { { patch_group: 'always', high_priority_list: ['openssl.x86_64'] } }
    let(:params) { base_params }

    context 'when set to never' do
      let(:params) { base_params.merge(high_priority_patch_group: 'never') }

      it { is_expected.to compile.with_all_deps }
      it { is_expected.to contain_schedule(hp_window).with_period('never') }
      it { is_expected.to contain_class('patching_as_code::linux::patchday').with_updates(['bash.x86_64', 'openssl.x86_64', 'glibc']).with_high_prio_updates([]) }
      it { is_expected.not_to contain_reboot_if_pending('Patching as Code High Priority') }
    end

    context 'when set to always' do
      let(:params) { base_params.merge(high_priority_patch_group: 'always') }

      it { is_expected.to compile.with_all_deps }
      it { is_expected.to contain_schedule(hp_window).with_range('00:00 - 23:59').with_repeat(1440) }

      it 'moves the listed updates from the normal run to the high priority run' do
        is_expected.to contain_class('patching_as_code::linux::patchday')
          .with_updates(['bash.x86_64', 'glibc'])
          .with_high_prio_updates(['openssl.x86_64'])
      end

      it { is_expected.to contain_reboot_if_pending('Patching as Code High Priority').with_os('linux').with_patch_window(hp_window) }

      context 'with a high_priority_list that matches nothing' do
        let(:params) { base_params.merge(high_priority_patch_group: 'always', high_priority_list: ['nothing']) }

        it { is_expected.to contain_class('patching_as_code::linux::patchday').with_updates(['bash.x86_64', 'openssl.x86_64', 'glibc']).with_high_prio_updates([]) }
        it { is_expected.not_to contain_reboot_if_pending('Patching as Code High Priority') }
      end

      context 'with a blocklist entry that is also on the high_priority_list' do
        let(:params) { base_params.merge(high_priority_patch_group: 'always', blocklist: ['openssl.x86_64']) }

        it { is_expected.to contain_class('patching_as_code::linux::patchday').with_updates(['bash.x86_64', 'glibc']).with_high_prio_updates([]) }
      end

      context 'with high_priority_only' do
        let(:params) { base_params.merge(high_priority_patch_group: 'always', high_priority_only: true) }

        it 'only installs the high priority updates' do
          is_expected.to contain_class('patching_as_code::linux::patchday')
            .with_updates([])
            .with_high_prio_updates(['openssl.x86_64'])
        end

        it { is_expected.not_to contain_reboot_if_pending('Patching as Code') }
        it { is_expected.not_to contain_reboot_if_pending('Patching as Code High Priority') }
      end

      context 'when the normal patch group is never' do
        let(:params) { base_params.merge(patch_group: 'never', high_priority_patch_group: 'always') }

        it 'still installs the high priority updates' do
          is_expected.to contain_class('patching_as_code::linux::patchday')
            .with_updates([])
            .with_high_prio_updates(['openssl.x86_64'])
        end
      end
    end

    # rspec-puppet caches catalogs by facts and params, not by the frozen clock,
    # so every frozen date also gets its own (unused) fact to keep them apart.
    context 'when set to a named group on its patch day' do
      let(:facts) { super().merge(frozen_date: '2026-12-10-hp') }
      let(:params) { base_params.merge(high_priority_patch_group: 'testing') } # Thursday, 2nd week

      before { freeze_puppet_time('2026-12-10 12:00:00') }

      it { is_expected.to compile.with_all_deps }
      it { is_expected.to contain_schedule(hp_window).with_range('07:00 - 09:00').with_repeat(4) }

      it 'installs only the listed updates on the high priority run' do
        is_expected.to contain_class('patching_as_code::linux::patchday')
          .with_updates(['bash.x86_64', 'glibc'])
          .with_high_prio_updates(['openssl.x86_64'])
      end

      it { is_expected.to contain_reboot_if_pending('Patching as Code High Priority').with_patch_window(hp_window) }

      context 'with high_priority_only' do
        let(:params) { base_params.merge(high_priority_patch_group: 'testing', high_priority_only: true) }

        it 'only installs the high priority updates' do
          is_expected.to contain_class('patching_as_code::linux::patchday')
            .with_updates([])
            .with_high_prio_updates(['openssl.x86_64'])
        end
      end
    end

    context 'when set to a named group off its patch day' do
      let(:facts) { super().merge(frozen_date: '2026-12-17-hp') }
      let(:params) { base_params.merge(high_priority_patch_group: 'testing') }

      before { freeze_puppet_time('2026-12-17 12:00:00') }

      it { is_expected.to compile.with_all_deps }
      it { is_expected.not_to contain_schedule(hp_window) }
      it { is_expected.to contain_class('patching_as_code::linux::patchday').with_updates(['bash.x86_64', 'openssl.x86_64', 'glibc']).with_high_prio_updates([]) }
      it { is_expected.not_to contain_reboot_if_pending('Patching as Code High Priority') }
    end
  end

  context 'with invalid input' do
    let(:facts) { PatchingFacts.redhat }

    context 'with an unknown patch group' do
      let(:params) { { patch_group: 'nonexistent' } }

      it { is_expected.to compile.and_raise_error(%r{Patch group nonexistent is not valid}) }
    end

    context 'with an unknown patch group in a list' do
      let(:params) { { patch_group: %w[always nonexistent] } }

      it { is_expected.to compile.and_raise_error(%r{Patch group nonexistent is not valid}) }
    end

    context 'with an unknown high priority patch group' do
      let(:params) { { patch_group: 'always', high_priority_patch_group: 'nonexistent' } }

      it { is_expected.to compile.and_raise_error(%r{High Priority Patch group nonexistent is not valid}) }
    end

    context 'with an unsupported plan_patch_fact' do
      let(:params) { { patch_group: 'always', plan_patch_fact: 'bogus' } }

      it { is_expected.to compile.and_raise_error(%r{Unsupported value for plan_patch_fact}) }
    end

    context 'without a usable puppet_confdir fact or extlib__puppet_config' do
      let(:facts) { PatchingFacts.redhat(puppet_confdir: '', extlib__puppet_config: { 'confdir' => '' }) }

      it { is_expected.to compile.and_raise_error(%r{depends on the puppetlabs/puppet_agent module or puppet/extlib}) }
    end

    context 'with a non-string patch_group' do
      let(:params) { { patch_group: 42 } }

      it { is_expected.to compile.and_raise_error(%r{patch_group}) }
    end
  end

  context 'with extlib__puppet_config instead of puppet_confdir' do
    let(:facts) { PatchingFacts.redhat(puppet_confdir: '', extlib__puppet_config: { 'confdir' => '/custom/conf' }) }

    it { is_expected.to contain_file('/custom/conf/patching_unsafe_processes') }
  end

  context 'with a puppet_confdir fact' do
    let(:facts) { PatchingFacts.redhat }

    it { is_expected.to contain_file('/etc/puppetlabs/puppet/patching_unsafe_processes').with_ensure('file') }
  end
end
