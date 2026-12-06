package core

import (
	"context"
	"crypto/tls"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"time"

	"github.com/metacubex/mihomo/component/ca"
	"github.com/metacubex/mihomo/component/dialer"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/ntp"
	"github.com/metacubex/mihomo/tunnel"
)

const (
	defaultDirectDownloadTimeout = 2 * time.Minute
	maxDirectDownloadBytes       = 64 << 20
)

func handleDownloadDirectProfile(params DirectDownloadParams) (*DirectDownloadResult, error) {
	if strings.TrimSpace(params.URL) == "" {
		return nil, errors.New("url is empty")
	}
	timeout := defaultDirectDownloadTimeout
	if params.Timeout > 0 {
		timeout = time.Duration(params.Timeout) * time.Millisecond
	}
	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, params.URL, nil)
	if err != nil {
		return nil, err
	}
	for key, value := range params.Headers {
		if strings.EqualFold(key, "connection") {
			continue
		}
		req.Header.Set(key, value)
	}

	transport := &http.Transport{
		ForceAttemptHTTP2:   true,
		TLSHandshakeTimeout: 30 * time.Second,
		TLSClientConfig: &tls.Config{
			RootCAs:            ca.GetCertPool(),
			Time:               ntp.Now,
			InsecureSkipVerify: params.SkipCertVerify,
		},
		DialContext: func(ctx context.Context, network, address string) (net.Conn, error) {
			if tunnel.Status() != tunnel.Running {
				return (&net.Dialer{Timeout: 30 * time.Second}).DialContext(ctx, network, address)
			}
			return dialer.DialContext(
				resolver.WithInitiator(ctx, resolver.InitiatorDirect),
				network,
				address,
				dialer.WithResolver(resolver.DirectHostResolver),
			)
		},
	}
	defer transport.CloseIdleConnections()

	client := &http.Client{
		Transport: transport,
		Timeout:   timeout,
	}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	if resp.StatusCode < http.StatusOK || resp.StatusCode >= http.StatusMultipleChoices {
		return nil, fmt.Errorf("HTTP %d", resp.StatusCode)
	}

	body, err := io.ReadAll(io.LimitReader(resp.Body, maxDirectDownloadBytes+1))
	if err != nil {
		return nil, err
	}
	if len(body) > maxDirectDownloadBytes {
		return nil, errors.New("profile exceeds maximum size")
	}

	headers := make(map[string][]string, len(resp.Header))
	for key, values := range resp.Header {
		headers[strings.ToLower(key)] = values
	}

	return &DirectDownloadResult{
		Headers: headers,
		Body:    body,
	}, nil
}
