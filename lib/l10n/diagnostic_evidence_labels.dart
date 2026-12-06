import 'dart:convert';
import 'package:nat_tester/reports/report_labels.dart';
import 'package:nat_tester/l10n/app_localizations.dart';

String diagnosticEvidenceLabel(AppLocalizations l10n, String code) =>
    switch (code) {
      'natNoStunResponse' => l10n.natNoStunResponse,
      'natNoAlternateEndpoint' => l10n.natNoAlternateEndpoint,
      'natResponseOriginMismatch' => l10n.natResponseOriginMismatch,
      'natUnknownOutboundInterface' => l10n.natUnknownOutboundInterface,
      'natInterfaceEnumerationFailed' => l10n.natInterfaceEnumerationFailed,
      'natResponsePortUnconfirmed' => l10n.natResponsePortUnconfirmed,
      'natLifetimeBelowPrecision' => l10n.natLifetimeBelowPrecision,
      'natHairpinUnconfirmed' => l10n.natHairpinUnconfirmed,
      'natPaddingProbePassed' => l10n.natPaddingProbePassed,
      'natOneWayHairpin' => l10n.natOneWayHairpin,
      'natTwoWayHairpin' => l10n.natTwoWayHairpin,
      _ => localizeDiagnosticText(l10n, code),
    };

/// Renders known diagnostic tokens while retaining protocol names and raw evidence.
String localizeDiagnosticText(AppLocalizations l10n, Object error) {
  final text = error.toString();
  return text.replaceAllMapped(
    RegExp(
      r'diagnostic\.([A-Za-z][A-Za-z0-9]*)(\[(?:"(?:[^"\\]|\\.)*"(?:,\s*)?)*\])?',
    ),
    (match) {
      final payload = match.group(2);
      final List<String> args;
      try {
        args = payload == null
            ? const []
            : (jsonDecode(payload) as List<dynamic>).cast<String>();
      } on FormatException {
        return match[0]!;
      }
      final code = match.group(1);
      if (args.isNotEmpty) {
        return switch ((code, args)) {
          ('natBindingTimedOut', [final endpoint]) => l10n.natBindingTimedOut(
            endpoint,
          ),
          ('natProbeFinished', [final mapping, final filtering]) =>
            l10n.natProbeFinished(
              reportStatus(l10n, mapping),
              reportStatus(l10n, filtering),
            ),
          ('natLifetimeSample', [final time, final alive]) =>
            l10n.natLifetimeSample(time, alive),
          ('natLifetimeLowerBound', [final time]) => l10n.natLifetimeLowerBound(
            time,
          ),
          ('natBindingError', [final code]) => l10n.natBindingError(code),
          ('natOptionalProbeFailed', [final stage, final error]) =>
            l10n.natOptionalProbeFailed(
              localizeDiagnosticText(l10n, stage),
              localizeDiagnosticText(l10n, error),
            ),
          ('turnConnectTarget', [final transport, final endpoint]) =>
            l10n.turnConnectTarget(transport, endpoint),
          ('turnRelayAllocated', [final relay, final endpoint]) =>
            l10n.turnRelayAllocated(relay, endpoint),
          ('turnRefreshSucceeded', [final seconds]) =>
            l10n.turnRefreshSucceeded(seconds),
          ('turnRelayReleased', [final relay]) => l10n.turnRelayReleased(relay),
          ('turnRelayReleaseUnconfirmed', [final relay]) =>
            l10n.turnRelayReleaseUnconfirmed(relay),
          ('stunResolvingHost', [final host]) => l10n.stunResolvingHost(host),
          ('stunSendingTo', [final endpoint]) => l10n.stunSendingTo(endpoint),
          ('stunInvalidResponseIgnored', [final error]) =>
            l10n.stunInvalidResponseIgnored(
              localizeDiagnosticText(l10n, error),
            ),
          ('stunUdpAttempt', [final attempt]) => l10n.stunUdpAttempt(attempt),
          ('dtlsHostVerified', [final host]) => l10n.dtlsHostVerified(host),
          ('quickBindingStep', [final family]) => l10n.quickBindingStep(family),
          ('quickBehaviorStep', [final family]) => l10n.quickBehaviorStep(
            family,
          ),
          ('quickBindingError', [final family, final error]) =>
            l10n.quickBindingError(family, localizeDiagnosticText(l10n, error)),
          ('quickBehaviorError', [final family, final error]) =>
            l10n.quickBehaviorError(
              family,
              localizeDiagnosticText(l10n, error),
            ),
          ('quickScanFailed', [final error]) => l10n.quickScanFailed(
            localizeDiagnosticText(l10n, error),
          ),
          ('stunTypeMethod', [final type, final method]) => l10n.stunTypeMethod(
            type,
            method,
          ),
          ('stunClass', [final value]) => l10n.stunClass(
            localizeDiagnosticText(l10n, value),
          ),
          ('stunFormat', [final value]) => l10n.stunFormat(
            localizeDiagnosticText(l10n, value),
          ),
          ('stunTransactionId', [final value]) => l10n.stunTransactionId(
            localizeDiagnosticText(l10n, value),
          ),
          (
            'turnChannelDetails',
            [final channel, final length, final padding],
          ) =>
            l10n.turnChannelDetails(channel, length, padding),
          (
            'stunBindingTiming',
            [final transport, final milliseconds, final count],
          ) =>
            l10n.stunBindingTiming(transport, milliseconds, count),
          ('stunLocalBindValue', [final endpoint]) => l10n.stunLocalBindValue(
            localizeDiagnosticText(l10n, endpoint),
          ),
          ('stunResponseSourceValue', [final endpoint]) =>
            l10n.stunResponseSourceValue(
              localizeDiagnosticText(l10n, endpoint),
            ),
          ('stunMappedEndpointValue', [final endpoint]) =>
            l10n.stunMappedEndpointValue(
              localizeDiagnosticText(l10n, endpoint),
            ),
          ('stunCertificateValue', [final certificate]) =>
            l10n.stunCertificateValue(
              localizeDiagnosticText(l10n, certificate),
            ),
          ('stunIntegrityVerified', [final attribute]) =>
            l10n.stunIntegrityVerified(attribute),
          ('stunIntegrityMissing', [final attribute]) =>
            l10n.stunIntegrityMissing(attribute),
          ('stunIntegrityCheckFailed', [final attribute]) =>
            l10n.stunIntegrityCheckFailed(attribute),
          ('dtlsLibraryFailed', [final error]) => l10n.dtlsLibraryFailed(
            localizeDiagnosticText(l10n, error),
          ),
          (
            'srvRecordDisplay',
            [final authority, final priority, final weight],
          ) =>
            l10n.srvRecordDisplay(authority, priority, weight),
          ('invalidDohResponse', [final status]) => l10n.invalidDohResponse(
            status,
          ),
          ('dnsStatusError', [final status]) => l10n.dnsStatusError(status),
          ('turnDataMissing', [final label]) => l10n.turnDataMissing(label),
          ('turnRequestFailed', [final method, final errorCode]) =>
            l10n.turnRequestFailed(method, errorCode),
          ('turnRequestTimedOut', [final method]) => l10n.turnRequestTimedOut(
            method,
          ),
          ('signalingHttpError', [final status, final code]) =>
            l10n.signalingHttpError(status, code),
          ('directMappingUnavailable', [final family]) =>
            l10n.directMappingUnavailable(family),
          ('udpAddressRequired', [final scheme]) => l10n.udpAddressRequired(
            scheme,
          ),
          ('gatewayProtocolError', [final protocol, final code]) =>
            l10n.gatewayProtocolError(protocol, code),
          ('upnpActionInvalid', [final action, final status]) =>
            l10n.upnpActionInvalid(action, status),
          ('upnpSoapError', [final code]) => l10n.upnpSoapError(code),
          ('upnpDescriptionFetchFailed', [final status]) =>
            l10n.upnpDescriptionFetchFailed(status),
          ('invalidIpAddress', [final address]) => l10n.invalidIpAddress(
            address,
          ),
          (
            'gatewayMappingAllocated',
            [final address, final port, final seconds],
          ) =>
            l10n.gatewayMappingAllocated(address, port, seconds),
          ('gatewayRemovalUnconfirmed', [final error]) =>
            l10n.gatewayRemovalUnconfirmed(localizeDiagnosticText(l10n, error)),
          ('bindingReplyError', [final reason]) => l10n.bindingReplyError(
            localizeDiagnosticText(l10n, reason),
          ),
          ('formatIntegerRequired', [final field]) =>
            l10n.formatIntegerRequired(localizeDiagnosticText(l10n, field)),
          ('formatIntegerMinimum', [final field, final min]) =>
            l10n.formatIntegerMinimum(localizeDiagnosticText(l10n, field), min),
          ('copyReportFailed', [final error]) => l10n.copyReportFailed(
            localizeDiagnosticText(l10n, error),
          ),
          ('tlsHandshakeFailed', [final error]) => l10n.tlsHandshakeFailed(
            localizeDiagnosticText(l10n, error),
          ),
          ('networkError', [final error]) => l10n.networkError(
            localizeDiagnosticText(l10n, error),
          ),
          ('alternateStunError', [final code]) => l10n.alternateStunError(
            localizeDiagnosticText(l10n, code),
          ),
          ('alternateReplyInconclusive', [final error]) =>
            l10n.alternateReplyInconclusive(
              localizeDiagnosticText(l10n, error),
            ),
          _ => match[0]!,
        };
      }
      return switch (code) {
        'natOptionalFiltering' => l10n.natOptionalFiltering,
        'natOptionalMapping' => l10n.natOptionalMapping,
        'natOptionalSecondaryUdp' => l10n.natOptionalSecondaryUdp,
        'natOptionalLifetime' => l10n.natOptionalLifetime,
        'natOptionalFragmentation' => l10n.natOptionalFragmentation,
        'turnCreatePermissionSucceeded' => l10n.turnCreatePermissionSucceeded,
        'turnTcpVerified' => l10n.turnTcpVerified,
        'turnSendDataVerified' => l10n.turnSendDataVerified,
        'turnChannelBound' => l10n.turnChannelBound,
        'turnChannelDataVerified' => l10n.turnChannelDataVerified,
        'turnConnectConfirmed' => l10n.turnConnectConfirmed,
        'turnConnectionBound' => l10n.turnConnectionBound,
        'stunMatchingResponse' => l10n.stunMatchingResponse,
        'dtlsStartHandshake' => l10n.dtlsStartHandshake,
        'dtlsSendingBinding' => l10n.dtlsSendingBinding,
        'tlsStartHandshake' => l10n.tlsStartHandshake,
        'stunConnectionEstablished' => l10n.stunConnectionEstablished,
        'quickInterfaceChanged' => l10n.quickInterfaceChanged,
        'turnAutoTransport' => l10n.turnAutoTransport,
        'stunRequestClass' => l10n.stunRequestClass,
        'stunIndicationClass' => l10n.stunIndicationClass,
        'stunSuccessClass' => l10n.stunSuccessClass,
        'stunErrorClass' => l10n.stunErrorClass,
        'stunLegacyFormat' => l10n.stunLegacyFormat,
        'stunHiddenValue' => l10n.stunHiddenValue,
        'stunLoopbackPassed' => l10n.stunLoopbackPassed,
        'turnProbeCancelled' => l10n.turnProbeCancelled,
        'turnConnectNotObserved' => l10n.turnConnectNotObserved,
        'quickScanNeedsUdp' => l10n.quickScanNeedsUdp,
        'iceThroughputNotSent' => l10n.iceThroughputNotSent,
        'iceThroughputAckIncomplete' => l10n.iceThroughputAckIncomplete,
        'iceDataSendFailed' => l10n.iceDataSendFailed,
        'notProvided' => l10n.notProvided,
        'invalidGatewaySource' => l10n.invalidGatewaySource,
        'invalidGatewayLease' => l10n.invalidGatewayLease,
        'gatewayRequestIncomplete' => l10n.gatewayRequestIncomplete,
        'gatewayNoResponse' => l10n.gatewayNoResponse,
        'pcpV2NotConfirmed' => l10n.pcpV2NotConfirmed,
        'httpsAddressTooLarge' => l10n.httpsAddressTooLarge,
        'upnpIpv4Required' => l10n.upnpIpv4Required,
        'upnpSsdpIncomplete' => l10n.upnpSsdpIncomplete,
        'upnpNoIgdResponse' => l10n.upnpNoIgdResponse,
        'upnpConnectionServiceMissing' => l10n.upnpConnectionServiceMissing,
        'upnpWanInvalid' => l10n.upnpWanInvalid,
        'upnpPortAlreadyMapped' => l10n.upnpPortAlreadyMapped,
        'upnpLeaseUnconfirmed' => l10n.upnpLeaseUnconfirmed,
        'upnpTemporaryLeaseUnverified' => l10n.upnpTemporaryLeaseUnverified,
        'upnpControlAddressMismatch' => l10n.upnpControlAddressMismatch,
        'upnpResponseTooLarge' => l10n.upnpResponseTooLarge,
        'upnpUnsupportedXmlDoctype' => l10n.upnpUnsupportedXmlDoctype,
        'interfacesChangedDuringRun' => l10n.interfacesChangedDuringRun,
        'secondStunServerRequired' => l10n.secondStunServerRequired,
        'gatewayAndLocalIpv4Required' => l10n.gatewayAndLocalIpv4Required,
        'temporaryMappingRemoved' => l10n.temporaryMappingRemoved,
        'noMappedBindingAddress' => l10n.noMappedBindingAddress,
        'directLanV4' => l10n.directLanV4,
        'directInterfaceV6' => l10n.directInterfaceV6,
        'directMappedV4' => l10n.directMappedV4,
        'directMappedV6' => l10n.directMappedV6,
        'maxIdleSeconds' => l10n.maxIdleSeconds,
        'localUdpPort' => l10n.localUdpPort,
        'alternateEndpointVerified' => l10n.alternateEndpointVerified,
        'alternateEndpointUnavailable' => l10n.alternateEndpointUnavailable,
        'srvRecordsUnavailable' => l10n.srvRecordsUnavailable,
        'invalidBindingSettings' => l10n.invalidBindingSettings,
        'packetInputTooLong' => l10n.packetInputTooLong,
        'reportTooLarge' => l10n.reportTooLarge,
        'reportArrayRequired' => l10n.reportArrayRequired,
        'appDirectoryUnavailable' => l10n.appDirectoryUnavailable,
        'stunUriRequired' => l10n.stunUriRequired,
        'signalingHttpsRequired' => l10n.signalingHttpsRequired,
        'signalingResponseTooLarge' => l10n.signalingResponseTooLarge,
        'turnCredentialsRequired' => l10n.turnCredentialsRequired,
        'invalidIceDescription' => l10n.invalidIceDescription,
        'icePolicyMismatch' => l10n.icePolicyMismatch,
        'probeFamilyMismatch' => l10n.probeFamilyMismatch,
        'udpVerificationNotSent' => l10n.udpVerificationNotSent,
        'inboundInviteRequired' => l10n.inboundInviteRequired,
        'invalidInviteVersion' => l10n.invalidInviteVersion,
        'invalidInviteTarget' => l10n.invalidInviteTarget,
        'invalidInviteDetails' => l10n.invalidInviteDetails,
        'inviteExpiredOrClockMismatch' => l10n.inviteExpiredOrClockMismatch,
        'unicastPeerAddressRequired' => l10n.unicastPeerAddressRequired,
        'invalidInboundPorts' => l10n.invalidInboundPorts,
        'inviteExpired' => l10n.inviteExpired,
        'inboundUdpNotSent' => l10n.inboundUdpNotSent,
        'tlsHandshakeTimeout' => l10n.tlsHandshakeTimeout,
        'missingStunTarget' => l10n.missingStunTarget,
        'invalidStunUriTransport' => l10n.invalidStunUriTransport,
        'invalidStunAddress' => l10n.invalidStunAddress,
        'invalidPortRange' => l10n.invalidPortRange,
        'stunsHostnameRequired' => l10n.stunsHostnameRequired,
        'invalidTimeoutOrRetries' => l10n.invalidTimeoutOrRetries,
        'dtlsNeedsModernStun' => l10n.dtlsNeedsModernStun,
        'onlyBindingSupported' => l10n.onlyBindingSupported,
        'sourceFamilyMismatch' => l10n.sourceFamilyMismatch,
        'noStunAddressForFamily' => l10n.noStunAddressForFamily,
        'udpSocketClosed' => l10n.udpSocketClosed,
        'stunUdpResponseTimeout' => l10n.stunUdpResponseTimeout,
        'invalidStunHeader' => l10n.invalidStunHeader,
        'connectionClosedBeforeBinding' => l10n.connectionClosedBeforeBinding,
        'dtlsDnsIdentityRequired' => l10n.dtlsDnsIdentityRequired,
        'dtlsPositiveTimeoutRequired' => l10n.dtlsPositiveTimeoutRequired,
        'dtlsAddressFamiliesMismatch' => l10n.dtlsAddressFamiliesMismatch,
        'dtlsChannelClosed' => l10n.dtlsChannelClosed,
        'dtlsPartialSend' => l10n.dtlsPartialSend,
        'dtlsCaTooLarge' => l10n.dtlsCaTooLarge,
        'dtlsCaHasNoCertificate' => l10n.dtlsCaHasNoCertificate,
        'loopbackMappingMismatch' => l10n.loopbackMappingMismatch,
        'dohHttpsRequired' => l10n.dohHttpsRequired,
        'srvHostnameRequired' => l10n.srvHostnameRequired,
        'dnsResponseTooLarge' => l10n.dnsResponseTooLarge,
        'dnsHeaderTruncated' => l10n.dnsHeaderTruncated,
        'invalidDnsResponse' => l10n.invalidDnsResponse,
        'dnsQuestionMismatch' => l10n.dnsQuestionMismatch,
        'dnsRecordHeaderTruncated' => l10n.dnsRecordHeaderTruncated,
        'dnsRecordTruncated' => l10n.dnsRecordTruncated,
        'srvRecordTruncated' => l10n.srvRecordTruncated,
        'invalidSrvTargetLength' => l10n.invalidSrvTargetLength,
        'srvServiceUnavailable' => l10n.srvServiceUnavailable,
        'invalidDnsNameEncoding' => l10n.invalidDnsNameEncoding,
        'invalidServerEntry' => l10n.invalidServerEntry,
        'stunUdpSendFailed' => l10n.stunUdpSendFailed,
        'invalidTurnCredentials' => l10n.invalidTurnCredentials,
        'tcpRelayNeedsTcpOrTls' => l10n.tcpRelayNeedsTcpOrTls,
        'invalidTurnRelayPair' => l10n.invalidTurnRelayPair,
        'turnConnectionIdMissing' => l10n.turnConnectionIdMissing,
        'turnTcpDataMismatch' => l10n.turnTcpDataMismatch,
        'turnTcpDataTimeout' => l10n.turnTcpDataTimeout,
        'invalidTurnAddress' => l10n.invalidTurnAddress,
        'turnTransportMismatch' => l10n.turnTransportMismatch,
        'noTurnAddress' => l10n.noTurnAddress,
        'turnServerClosed' => l10n.turnServerClosed,
        'invalidTurnFrameHeader' => l10n.invalidTurnFrameHeader,
        'turnRelayAddressMissing' => l10n.turnRelayAddressMissing,
        'turnRelayFamilyMismatch' => l10n.turnRelayFamilyMismatch,
        'turnIntegrityFailed' => l10n.turnIntegrityFailed,
        'turnAuthenticationMissingChallenge' =>
          l10n.turnAuthenticationMissingChallenge,
        'turnAuthenticationIncomplete' => l10n.turnAuthenticationIncomplete,
        'invalidStunShortTermCredentials' =>
          l10n.invalidStunShortTermCredentials,
        'invalidHexInput' => l10n.invalidHexInput,
        'stunLengthMismatch' => l10n.stunLengthMismatch,
        'stunAttributeOutOfBounds' => l10n.stunAttributeOutOfBounds,
        'stunFingerprintFailed' => l10n.stunFingerprintFailed,
        'stunIntegrityAttrsInvalid' => l10n.stunIntegrityAttrsInvalid,
        'channelDataLengthMismatch' => l10n.channelDataLengthMismatch,
        'stunHeaderTooShort' => l10n.stunHeaderTooShort,
        'stunCredentialsNeedModernFormat' =>
          l10n.stunCredentialsNeedModernFormat,
        'stunSoftwareBytesLimit' => l10n.stunSoftwareBytesLimit,
        'stunRequestTooLarge' => l10n.stunRequestTooLarge,
        'invalidStunTransactionId' => l10n.invalidStunTransactionId,
        'monitorSourceFamilyMismatch' => l10n.monitorSourceFamilyMismatch,
        'monitorAlreadyBusy' => l10n.monitorAlreadyBusy,
        'noUsableServerAddress' => l10n.noUsableServerAddress,
        'noDirectCandidate' => l10n.noDirectCandidate,
        'directSessionUnavailable' => l10n.directSessionUnavailable,
        'invalidDirectCode' => l10n.invalidDirectCode,
        'peerDirectCodeRequired' => l10n.peerDirectCodeRequired,
        'invalidDirectCandidateCount' => l10n.invalidDirectCandidateCount,
        'invalidDirectEndpoint' => l10n.invalidDirectEndpoint,
        'invalidDirectAddress' => l10n.invalidDirectAddress,
        'invalidNatProbeTiming' => l10n.invalidNatProbeTiming,
        'natSoftwareCharacterLimit' => l10n.natSoftwareCharacterLimit,
        'natNeedsUdpStunAddress' => l10n.natNeedsUdpStunAddress,
        'invalidLocalBindAddress' => l10n.invalidLocalBindAddress,
        'localBindFamilyMismatch' => l10n.localBindFamilyMismatch,
        'noUsableStunServerAddress' => l10n.noUsableStunServerAddress,
        _ => match[0]!,
      };
    },
  );
}
