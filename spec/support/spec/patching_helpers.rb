# frozen_string_literal: true

# Stand-in for the os_patching module. It is not a dependency of this module,
# but patching_as_code declares it unless pe_patch is available, and notifies
# the two exec resources below.
OS_PATCHING_STUB = <<~PP
  class os_patching (String $patch_window = '', Boolean $fact_upload = true) {
    exec { 'os_patching::exec::fact': command => 'noop', path => ['/bin', 'C:/Windows'], refreshonly => true }
    exec { 'os_patching::exec::fact_upload': command => 'noop', path => ['/bin', 'C:/Windows'], refreshonly => true }
  }
PP

# Fact sets for the module's own facts on the platforms the unit specs cover.
# Deliberately explicit (not facterdb) so that they do not depend on the host
# running the specs or on the facterdb release.
module PatchingFacts
  LINUX_UPDATES = {
    'package_updates' => ['bash.x86_64', 'openssl.x86_64', 'glibc.x86_64', 'glibc.i686'],
    'security_package_updates' => ['openssl.x86_64'],
  }.freeze

  WINDOWS_UPDATES = {
    'missing_update_kbs' => %w[KB5001 KB5002],
    'missing_security_kbs' => ['KB5002'],
  }.freeze

  NETWORKING = { 'ip' => '10.0.0.5', 'hostname' => 'node', 'domain' => 'example.com', 'fqdn' => 'node.example.com' }.freeze

  def self.redhat(overrides = {})
    {
      networking: NETWORKING,
      kernel: 'Linux',
      os: { 'family' => 'RedHat', 'name' => 'RedHat', 'release' => { 'major' => '9', 'full' => '9.4' } },
      puppet_confdir: '/etc/puppetlabs/puppet',
      puppet_vardir: '/opt/puppetlabs/puppet/cache',
      package_provider: 'dnf',
      patching_as_code_utc_offset: 0.0,
      metered_link: false,
      patch_unsafe_process_active: false,
      os_patching: LINUX_UPDATES,
    }.merge(overrides)
  end

  def self.debian(overrides = {})
    {
      networking: NETWORKING,
      kernel: 'Linux',
      os: { 'family' => 'Debian', 'name' => 'Debian', 'release' => { 'major' => '12', 'full' => '12.5' } },
      puppet_confdir: '/etc/puppetlabs/puppet',
      puppet_vardir: '/opt/puppetlabs/puppet/cache',
      package_provider: 'apt',
      patching_as_code_utc_offset: 0.0,
      metered_link: false,
      patch_unsafe_process_active: false,
      os_patching: LINUX_UPDATES,
    }.merge(overrides)
  end

  def self.windows(overrides = {})
    {
      networking: NETWORKING,
      kernel: 'windows',
      os: { 'family' => 'windows', 'name' => 'windows', 'release' => { 'major' => '2022', 'full' => '2022' } },
      puppet_confdir: 'C:/ProgramData/PuppetLabs/puppet/etc',
      puppet_vardir: 'C:/ProgramData/PuppetLabs/puppet/cache',
      patching_as_code_utc_offset: 0.0,
      metered_link: false,
      patch_unsafe_process_active: false,
      os_patching: WINDOWS_UPDATES,
    }.merge(overrides)
  end
end
