class Addrinfo
  def ipv4_loopback? = ipv4? && __address_bytes[0] == 127
  def ipv4_multicast? = ipv4? && (224..239).cover?(__address_bytes[0])
  def ipv4_private? = ipv4? && ((first, second = __address_bytes)[0] == 10 || (first == 172 && (16..31).cover?(second)) || (first == 192 && second == 168))
  def ipv6_loopback? = ipv6? && __address_bytes == [0] * 15 + [1]
  def ipv6_unspecified? = ipv6? && __address_bytes == [0] * 16
  def ipv6_multicast? = ipv6? && __address_bytes[0] == 0xff
  def ipv6_linklocal? = ipv6? && __address_bytes[0] == 0xfe && __address_bytes[1] & 0xc0 == 0x80
  def ipv6_unique_local? = ipv6? && __address_bytes[0] & 0xfe == 0xfc
  def ipv6_v4mapped? = ipv6? && __address_bytes[0, 12] == [0] * 10 + [0xff, 0xff]

  # Where struct sockaddr_in and sockaddr_in6 have the address
  def __address_bytes = to_sockaddr.byteslice(ipv4? ? 4 : 8, ipv4? ? 4 : 16).bytes
end
