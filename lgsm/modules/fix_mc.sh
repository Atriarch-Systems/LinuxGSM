#!/bin/bash
# LinuxGSM fix_mc.sh module
# Author: Atriarch Systems
# Website: https://linuxgsm.com
# Description: Resolves various issues with Minecraft Java Edition.
# Syncs the port and query port from LinuxGSM common.cfg to server.properties,
# since Minecraft Java does not accept a port CLI argument and reads exclusively
# from server.properties.

moduleselfname="$(basename "$(readlink -f "${BASH_SOURCE[0]}")")"

# Fix: Sync server-port and query.port in server.properties from LinuxGSM port config.
# Minecraft Java Edition reads its bind port exclusively from server.properties.
# LinuxGSM sets "port" in common.cfg but this is only used for monitoring/display,
# not propagated to server.properties. Without this fix, MC binds to the default
# port (25565) while the container/K8s forwards to the allocated port.
#
# The configured port must be re-read from the config files here. By the time fix.sh
# runs, command_start.sh has already run check.sh -> check_ip.sh -> info_game.sh,
# which overwrites ${port} and ${queryport} with the values *in server.properties*.
# Comparing those against server.properties is always equal, so a server that once
# bound 25565 stayed on 25565 forever.

# Prints the value of a config variable as LinuxGSM's own load order resolves it
# (_default, common, secrets-common, <instance>, secrets-<instance>; later wins).
fn_fix_mc_configured() {
	(
		unset "${1}"
		for cfg in "_default.cfg" "common.cfg" "secrets-common.cfg" "${selfname}.cfg" "secrets-${selfname}.cfg"; do
			if [ -f "${configdirserver}/${cfg}" ]; then
				# shellcheck disable=SC1090
				source "${configdirserver}/${cfg}" > /dev/null 2>&1
			fi
		done
		echo "${!1}"
	)
}

# Sets key=value in server.properties, appending the key if it is missing.
fn_fix_mc_set_property() {
	local key="${1}" value="${2}" current
	current=$(grep -s "^${key//./\\.}=" "${servercfgfullpath}" | head -n 1 | cut -d= -f2-)
	if [ "${current}" != "${value}" ]; then
		fixname="${key} sync (${current:-unset} -> ${value})"
		fn_fix_msg_start
		if grep -qs "^${key//./\\.}=" "${servercfgfullpath}"; then
			sed -i "s/^${key//./\\.}=.*/${key}=${value}/" "${servercfgfullpath}"
		else
			echo "${key}=${value}" >> "${servercfgfullpath}"
		fi
		fn_fix_msg_end
	fi
}

if [ -f "${servercfgfullpath}" ]; then
	configuredport="$(fn_fix_mc_configured port)"
	configuredqueryport="$(fn_fix_mc_configured queryport)"
	# Same fallback as info_game.sh: the query listener shares the game port number.
	configuredqueryport="${configuredqueryport:-${configuredport}}"
	if [ -n "${configuredport}" ]; then
		fn_fix_mc_set_property "server-port" "${configuredport}"
		port="${configuredport}"
	fi
	if [ -n "${configuredqueryport}" ]; then
		fn_fix_mc_set_property "query.port" "${configuredqueryport}"
		queryport="${configuredqueryport}"
	fi
fi
