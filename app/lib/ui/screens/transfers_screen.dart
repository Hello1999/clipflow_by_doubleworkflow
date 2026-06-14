import 'package:flutter/material.dart';
import '../../core/theme/cf_theme.dart';
import '../../core/sync/lan_state.dart';
import '../../core/file/file_transfer_service.dart';

class TransfersPage extends StatelessWidget {
  const TransfersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final lan = context.lanState;
    if (lan == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: lan.fileTransferState,
      builder: (ctx, _) {
        final t = ctx.cfTheme;
        final transfers = lan.fileTransferState.activeTransfers;
        if (transfers.isEmpty) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.swap_vert_rounded, size: 48, color: t.text3),
              const SizedBox(height: 12),
              Text('暂无文件传输记录', style: cfUI(size: 14, color: t.text3)),
            ]),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 80),
          itemCount: transfers.length,
          separatorBuilder: (context, i) => const SizedBox(height: 10),
          itemBuilder: (_, i) =>
              _TransferCard(transfer: transfers[i], lan: lan),
        );
      },
    );
  }
}

class _TransferCard extends StatelessWidget {
  final FileTransfer transfer;
  final LanState lan;
  const _TransferCard({required this.transfer, required this.lan});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final status = transfer.status;
    final isOutgoing = transfer.isOutgoing;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(
            isOutgoing ? Icons.upload_rounded : Icons.download_rounded,
            size: 15,
            color: t.text3,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              transfer.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: cfUI(size: 13, weight: FontWeight.w600, color: t.text),
            ),
          ),
          _StatusBadge(status: status),
        ]),
        const SizedBox(height: 4),
        Text(
          '${isOutgoing ? '→' : '←'} ${transfer.peerName}  ·  ${_fmt(transfer.fileSize)}',
          style: cfUI(size: 11, color: t.text3),
        ),
        if (status == TransferStatus.transferring) ...[
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: transfer.progress,
              backgroundColor: t.border,
              color: t.accent,
              minHeight: 4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${(transfer.progress * 100).toStringAsFixed(0)}%  ·  '
            '${_fmt(transfer.bytesTransferred)} / ${_fmt(transfer.fileSize)}',
            style: cfUI(size: 11, color: t.text3),
          ),
        ],
        if (!isOutgoing && status == TransferStatus.pending) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () =>
                    lan.orchestrator.fileTransfer.reject(transfer.transferId),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE11D48),
                  side: const BorderSide(color: Color(0xFFE11D48)),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: Text('拒绝',
                    style: cfUI(
                        size: 13,
                        weight: FontWeight.w600,
                        color: const Color(0xFFE11D48))),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                onPressed: () =>
                    lan.orchestrator.fileTransfer.accept(transfer.transferId),
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.accent,
                  foregroundColor: t.onAccent,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: Text('接受',
                    style: cfUI(
                        size: 13,
                        weight: FontWeight.w600,
                        color: t.onAccent)),
              ),
            ),
          ]),
        ],
      ]),
    );
  }

  String _fmt(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

class _StatusBadge extends StatelessWidget {
  final TransferStatus status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final t = context.cfTheme;
    final (label, color) = switch (status) {
      TransferStatus.pending => ('等待确认', t.amber),
      TransferStatus.accepted => ('已接受', t.accentText),
      TransferStatus.transferring => ('传输中', t.accentText),
      TransferStatus.done => ('完成', t.green),
      TransferStatus.failed => ('失败', const Color(0xFFE11D48)),
      TransferStatus.rejected => ('已拒绝', t.text3),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(label,
          style: cfUI(size: 11, weight: FontWeight.w600, color: color)),
    );
  }
}
