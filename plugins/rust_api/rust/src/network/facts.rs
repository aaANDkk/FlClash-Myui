//! What a dial depends on. A notification that leaves these unchanged is noise.

use std::collections::{BTreeMap, BTreeSet};
use std::net::{IpAddr, Ipv6Addr};

use crate::api::network::NetworkState;

const IF_TYPE_PPP: u32 = 23;
const IF_TYPE_IEEE80211: u32 = 71;
const IF_TYPE_TUNNEL: u32 = 131;

/// Only a temporary IPv6 address rotates, so only it counts by its prefix.
pub fn routable(address: IpAddr, prefix: u8, temporary: bool) -> Option<(IpAddr, u8)> {
    match address {
        IpAddr::V4(v4) => (!v4.is_loopback() && !v4.is_link_local() && !v4.is_unspecified())
            .then_some((address, prefix)),
        IpAddr::V6(v6) => {
            let link_local = v6.segments()[0] & 0xffc0 == 0xfe80;
            if v6.is_loopback() || v6.is_unspecified() || link_local {
                return None;
            }
            if !temporary {
                return Some((address, prefix));
            }
            let host_bits = 128 - u32::from(prefix.min(128));
            let mask = u128::MAX.checked_shl(host_bits).unwrap_or(0);
            let network = Ipv6Addr::from(u128::from(v6) & mask);
            Some((IpAddr::V6(network), prefix))
        }
    }
}

pub struct DefaultRoute {
    pub interface: u64,
    pub next_hop: IpAddr,
    pub metric: u64,
    pub connected: bool,
}

pub fn effective<'a>(
    routes: impl IntoIterator<Item = &'a DefaultRoute>,
) -> BTreeSet<(u64, IpAddr)> {
    let mut best: BTreeMap<bool, (u64, BTreeSet<(u64, IpAddr)>)> = BTreeMap::new();
    for route in routes.into_iter().filter(|route| route.connected) {
        let (metric, taken) = best
            .entry(route.next_hop.is_ipv4())
            .or_insert_with(|| (route.metric, BTreeSet::new()));
        if route.metric < *metric {
            *metric = route.metric;
            taken.clear();
        }
        if route.metric == *metric {
            taken.insert((route.interface, route.next_hop));
        }
    }
    best.into_values().flat_map(|(_, taken)| taken).collect()
}

/// connectivity_plus's wifi and vpn: an up adapter holding a default route,
/// as NLM connects it. wintun, the Core's TUN, is a virtual adapter: neither.
fn transports(up: &[(u32, u64)], routes: &[DefaultRoute]) -> NetworkState {
    let mut state = NetworkState {
        wifi: false,
        vpn: false,
    };
    for &(if_type, interface) in up {
        if !routes.iter().any(|route| route.interface == interface) {
            continue;
        }
        state.wifi |= if_type == IF_TYPE_IEEE80211;
        state.vpn |= matches!(if_type, IF_TYPE_PPP | IF_TYPE_TUNNEL);
    }
    state
}

#[derive(PartialEq)]
pub struct Reading {
    pub state: NetworkState,
    routes: BTreeSet<(u64, IpAddr)>,
    addresses: BTreeSet<(u64, IpAddr, u8)>,
}

impl Reading {
    pub fn new(
        up: &[(u32, u64)],
        routes: &[DefaultRoute],
        addresses: BTreeSet<(u64, IpAddr, u8)>,
    ) -> Self {
        Self {
            state: transports(up, routes),
            routes: effective(routes),
            addresses,
        }
    }
}

/// A second read could fail and lose a change the callbacks already took.
pub fn published(known: &Option<Reading>) -> Option<NetworkState> {
    known.as_ref().map(|reading| reading.state)
}

/// Keeps the last successful reading, and says whether this one differs from it.
pub fn moved<T: PartialEq>(known: &mut Option<T>, read: Option<T>) -> bool {
    let Some(read) = read else {
        return false;
    };
    let moved = known.as_ref() != Some(&read);
    *known = Some(read);
    moved
}

#[cfg(test)]
mod tests {
    use super::*;

    fn reading(address: &str, prefix: u8) -> Option<(IpAddr, u8)> {
        routable(address.parse().unwrap(), prefix, false)
    }

    fn temporary(address: &str) -> Option<(IpAddr, u8)> {
        routable(address.parse().unwrap(), 64, true)
    }

    fn route(interface: u64, next_hop: &str, metric: u64) -> DefaultRoute {
        DefaultRoute {
            interface,
            next_hop: next_hop.parse().unwrap(),
            metric,
            connected: true,
        }
    }

    #[test]
    fn link_local_and_loopback_addresses_are_not_routable() {
        for address in ["127.0.0.1", "169.254.9.9", "0.0.0.0", "::1", "fe80::1"] {
            assert_eq!(reading(address, 64), None, "{address}");
        }
    }

    #[test]
    fn an_address_or_mask_change_differs() {
        assert_ne!(reading("10.1.2.3", 24), reading("10.1.2.3", 16));
        assert_ne!(reading("10.1.2.3", 24), reading("10.1.2.4", 24));
        assert_ne!(reading("2001:db8:1::10", 64), reading("2001:db8:1::20", 64));
    }

    #[test]
    fn a_temporary_ipv6_address_counts_by_its_prefix() {
        assert_eq!(temporary("2001:db8:1::aaaa"), temporary("2001:db8:1::bbbb"));
        assert_ne!(temporary("2001:db8:1::aaaa"), temporary("2001:db8:2::aaaa"));
    }

    #[test]
    fn a_standby_route_does_not_count_until_it_takes_over() {
        let before = effective(&[route(1, "10.0.0.1", 25), route(2, "10.1.0.1", 50)]);

        assert_eq!(
            effective(&[route(1, "10.0.0.1", 30), route(2, "10.1.0.1", 40)]),
            before
        );
        assert_eq!(effective(&[route(1, "10.0.0.1", 25)]), before);
        assert_ne!(
            effective(&[route(1, "10.0.0.1", 60), route(2, "10.1.0.1", 50)]),
            before
        );
        assert_ne!(
            effective(&[route(1, "10.0.0.254", 25), route(2, "10.1.0.1", 50)]),
            before
        );
        assert_ne!(effective(&[route(2, "10.1.0.1", 50)]), before);
    }

    #[test]
    fn each_address_family_has_its_own_effective_route() {
        let routes = effective(&[route(1, "10.0.0.1", 25), route(2, "fe80::1", 500)]);

        assert_eq!(routes.len(), 2);
    }

    #[test]
    fn a_standby_default_route_on_wifi_changes_what_is_published() {
        let up = [(6, 1), (IF_TYPE_IEEE80211, 2)];
        let read = |routes: &[DefaultRoute]| Reading::new(&up, routes, BTreeSet::new());
        let wired = read(&[route(1, "10.0.0.1", 25)]);
        let both = read(&[route(1, "10.0.0.1", 25), route(2, "10.1.0.1", 50)]);

        assert!(wired != both);
        assert!(!wired.state.wifi && both.state.wifi);
    }

    #[test]
    fn a_disconnected_interface_keeps_its_transport_but_carries_nothing() {
        let unplugged = DefaultRoute {
            connected: false,
            ..route(1, "10.0.0.1", 25)
        };

        assert!(transports(&[(IF_TYPE_IEEE80211, 1)], std::slice::from_ref(&unplugged)).wifi);
        assert!(effective(&[unplugged]).is_empty());
    }

    #[test]
    fn the_last_successful_reading_is_published() {
        let up = [(IF_TYPE_IEEE80211, 2)];
        let read = |routes: &[DefaultRoute]| Some(Reading::new(&up, routes, BTreeSet::new()));
        let mut known = None;
        assert!(published(&known).is_none());
        assert!(moved(&mut known, read(&[])));

        assert!(!moved(&mut known, None));
        assert!(published(&known).is_some_and(|state| !state.wifi));

        assert!(moved(&mut known, read(&[route(2, "10.1.0.1", 50)])));
        assert!(published(&known).is_some_and(|state| state.wifi));
    }

    #[test]
    fn a_failed_reading_keeps_the_last_one() {
        let mut known = Some(1);

        assert!(!moved(&mut known, None));
        assert!(!moved(&mut known, Some(1)));
        assert!(moved(&mut known, Some(2)));
        assert_eq!(known, Some(2));
    }
}
