<script setup>
import { fetchSaderDocuments } from '@/api/documents';
import DocumentsTable from '@/components/DocumentsTable.vue';
import DocumentViewerDialog from '@/components/DocumentViewerDialog.vue';
import { useDocuments } from '@/composables/useDocuments';

const { documents, loading, error, range, selected, load, open, close } =
  useDocuments(fetchSaderDocuments);
</script>

<template>
  <div class="flex h-full min-h-0 flex-col">
    <DocumentsTable
      :documents="documents"
      :loading="loading"
      :error="error"
      :range="range"
      party-label="الجهة المرسل إليها"
      show-confirmed
      @refresh="load"
      @range-change="load"
      @open="open"
    />

    <DocumentViewerDialog inbox="sader" :document="selected" @close="close" />
  </div>
</template>
